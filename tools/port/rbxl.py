"""Читает .rbxl (двоичный) без Roblox Studio. Нужны numpy, lz4, zstandard."""
import struct, collections
import numpy as np

AX = [(1,0,0),(0,1,0),(0,0,1),(-1,0,0),(0,-1,0),(0,0,-1)]

def _untrans(b, n, w=4):
    return np.frombuffer(b, np.uint8, w*n).reshape(w, n).T.copy()

def ints(b, n):
    u = _untrans(b, n).view('>u4').reshape(n).astype(np.uint32)
    return ((u >> 1) ^ (0 - (u & 1)).astype(np.uint32)).astype(np.uint32).view(np.int32)

def floats(b, n):
    u = _untrans(b, n).view('>u4').reshape(n).astype(np.uint32)
    return ((u >> 1) | (u << 31)).astype(np.uint32).view(np.float32)

class Place:
    def __init__(self, path):
        d = open(path, 'rb').read()
        assert d[:8] == b'<roblox!', 'это не двоичный rbxl'
        p = 32
        self.cls, self.byname, self.raw, self.sstr = {}, {}, {}, []
        while p < len(d):
            name = d[p:p+4].rstrip(b'\0'); c, u = struct.unpack_from('<II', d, p+4); p += 16
            if c == 0: body = d[p:p+u]; p += u
            else:
                body = d[p:p+c]; p += c
                if body[:4] == b'\x28\xb5\x2f\xfd':
                    import zstandard; body = zstandard.ZstdDecompressor().decompress(body, max_output_size=u)
                else:
                    import lz4.block; body = lz4.block.decompress(body, uncompressed_size=u)
            if name == b'INST':
                i, n = struct.unpack_from('<II', body); o = 8+n; cn = body[8:o].decode(); svc = body[o]
                k = struct.unpack_from('<I', body, o+1)[0]
                refs = np.cumsum(ints(body[o+5:], k).astype(np.int64)); self.cls[i] = (cn, refs); self.byname[cn] = i
            elif name == b'PROP':
                i, n = struct.unpack_from('<II', body); self.raw[(i, body[8:8+n].decode())] = body[8+n:]
            elif name == b'SSTR':
                _, k = struct.unpack_from('<II', body); o = 8
                for _ in range(k):
                    o += 16; n = struct.unpack_from('<I', body, o)[0]; o += 4; self.sstr.append(body[o:o+n]); o += n
            elif name == b'PRNT':
                k = struct.unpack_from('<I', body, 1)[0]
                self.child = np.cumsum(ints(body[5:], k).astype(np.int64)); self.parent = np.cumsum(ints(body[5+4*k:], k).astype(np.int64))
        m = int(self.child.max())+1
        self.par = np.full(m, -1, np.int64); self.par[self.child] = self.parent
        self.kind = [None]*m; self.idx = np.zeros(m, np.int64)
        for cn, refs in self.cls.values():
            for k, r in enumerate(refs.tolist()): self.kind[r] = cn; self.idx[r] = k
        self._names = {}

    def refs(self, cn): return self.cls[self.byname[cn]][1] if cn in self.byname else np.array([], np.int64)
    def has(self, cn, prop): return cn in self.byname and (self.byname[cn], prop) in self.raw

    def get(self, cn, prop):
        i = self.byname[cn]; n = len(self.cls[i][1]); b = self.raw[(i, prop)]; t = b[0]; b = b[1:]
        if t == 1:
            out, o = [], 0
            for _ in range(n):
                k = struct.unpack_from('<I', b, o)[0]; out.append(b[o+4:o+4+k]); o += 4+k
            return out
        if t == 2: return np.frombuffer(b, np.uint8, n).astype(bool)
        if t in (3,): return ints(b, n)
        if t == 4: return floats(b, n)
        if t == 5: return np.frombuffer(b, '<f8', n)
        if t in (11, 0x12, 0x1c): return _untrans(b, n).view('>u4').reshape(n).astype(np.uint32)
        if t == 12: return np.column_stack([floats(b[4*n*a:], n) for a in range(3)])
        if t == 13: return np.column_stack([floats(b[4*n*a:], n) for a in range(2)])
        if t == 14: return np.column_stack([floats(b[4*n*a:], n) for a in range(3)])
        if t == 0x10:
            R = np.empty((n,3,3), np.float32); o = 0
            for k in range(n):
                q = b[o]; o += 1
                if q == 0: R[k] = np.frombuffer(b, '<f4', 9, o).reshape(3,3); o += 36
                else:
                    r, u = np.array(AX[(q-1)//6]), np.array(AX[(q-1)%6]); R[k] = np.column_stack([r, u, np.cross(r, u)])
            return R, np.column_stack([floats(b[o+4*n*a:], n) for a in range(3)])
        if t == 0x13: return np.cumsum(ints(b, n).astype(np.int64))
        if t == 0x1a: return np.frombuffer(b, np.uint8, 3*n).reshape(3, n).T
        return ('type', t, b)

    def name(self, r):
        cn = self.kind[r]
        if cn not in self._names: self._names[cn] = [x.decode('utf8','replace') for x in self.get(cn, 'Name')]
        return self._names[cn][self.idx[r]]

    def path(self, r):
        out = []
        while r != -1: out.append(self.name(r)); r = int(self.par[r])
        return '/'.join(out[::-1])
