import math
from Variates import Exponential

def lam(t, m, p, b, a):
    if p-b <= t < p:
        return (m/b)*(t + b - p)
    elif p <= t < p+a:
        return (m/a)*(p + a - t)
    else: return 0

def LAM(t, m, p, b, a):
    if t < p-b: return 0
    elif p-b <= t < p:
        return (m/(2*b)) * (b-p+t)**2
    elif p <= t < p+a:
        return (-m*(p-t)**2 + a*(m*b + 2*m*(t-p)))/(2*a)
    else: return m*(b+a)/2

def iLAM(x, m, p, b, a):
    if 0 <= x < m*b/2:
        return p-b + math.sqrt(2*b*x/m)
    elif m*b/2 <= x < m*(b+a)/2:
        return (p + a - math.sqrt((a/m)*(a*m + b*m - 2*x)))
    else: return None


def gen_arrival(a_trace, a_i, m, p, b, a):
    return iLAM(LAM(a_i, m, p, b, a) + Exponential(1.0, a_trace), m, p, b, a)