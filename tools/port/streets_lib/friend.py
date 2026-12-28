"""детали домов друга: их нельзя ни снимать, ни двигать"""
import re,numpy as np
NOT=re.compile(r'daraxt|_yer|_kocha|_yol|quvur|chiroq|_xiyobon')
LOW=.6                                       # безымянное ниже этого: земля, газон, плитка, а не дом
def houses(own,P):
    top=P[:,7]+np.abs(P[:,4:7]).sum(1)/2
    return np.array([(':' in o or (o=='?' and P[i,19]>0 and top[i]>LOW)) and not NOT.search(o) for i,o in enumerate(own)])
