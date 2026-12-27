"""детали домов друга: их нельзя ни снимать, ни двигать"""
import re,numpy as np
NOT=re.compile(r'daraxt|_yer|_kocha|_yol|quvur|chiroq|_xiyobon')
def houses(own,P):return np.array([(':' in o or (o=='?' and P[i,19]>0)) and not NOT.search(o) for i,o in enumerate(own)])
