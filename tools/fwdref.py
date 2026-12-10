import sys
sys.path.insert(0,'/home/claude/tools')
from luacheck import lex
for p in sys.argv[1:]:
    toks=lex(open(p,encoding='utf-8').read())
    depth=0; decl={}; stack=[]
    for i,(k,v,l) in enumerate(toks):
        if k=='name':
            if v in ('function','if','repeat') : stack.append(v)
            elif v=='do':
                if stack and stack[-1] in ('for','while'): stack[-1]+='do'
                else: stack.append('do')
            elif v in ('for','while'): stack.append(v)
            elif v in ('end','until'):
                if stack: stack.pop()
            pv=toks[i-1][1] if i else ''
            # top-level local declaration (stack empty, or just entered 'function' for local function)
            if pv=='local' and not stack: decl.setdefault(v,i)
            if pv=='function' and i>1 and toks[i-2][1]=='local' and len(stack)==1: decl.setdefault(v,i)
    issues=set()
    # function params named the same are fine if inside that function... approximate: ignore names also used as params anywhere
    params=set()
    for i,(k,v,l) in enumerate(toks):
        if v=='function':
            j=i+1
            while toks[j][1]!='(': j+=1
            j+=1
            while toks[j][1]!=')':
                if toks[j][0]=='name': params.add(toks[j][1])
                j+=1
        if v=='for':
            j=i+1
            while toks[j][1] not in ('=','in'):
                if toks[j][0]=='name': params.add(toks[j][1])
                j+=1
    for i,(k,v,l) in enumerate(toks):
        if k!='name' or v not in decl or v in params: continue
        prev=toks[i-1][1] if i else ''
        if prev in ('.',':'): continue
        nxt=toks[i+1][1] if i+1<len(toks) else ''
        if nxt=='=' and prev in ('{',','): continue
        if i<decl[v]: issues.add((v,l))
    if issues: print(p, sorted(issues))
