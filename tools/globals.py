import sys
sys.path.insert(0,'/home/claude/tools')
from luacheck import lex
KW=set("and break do else elseif end false for function if in local nil not or repeat return then true until while continue".split())
GLOB=set("game workspace script Instance Vector3 Vector2 CFrame Color3 UDim UDim2 Enum math string table task pairs ipairs tostring tonumber type typeof print warn error pcall require setmetatable getmetatable os Random NumberRange NumberSequence ColorSequence ColorSequenceKeypoint TweenInfo assert select next rawget unpack self xpcall".split())
for p in sys.argv[1:]:
    toks=lex(open(p,encoding='utf-8').read())
    declared=set()
    for i,(k,v,l) in enumerate(toks):
        if k!='name': continue
        prev=toks[i-1] if i else ('op','',0)
        # declarations: local a, b ; function name ; params ; for vars
        if prev[1] in ('local',) or (prev[1]==',' ) or prev[1]=='function' or prev[1]=='for':
            declared.add(v)
    # params: after 'function' [name(.name|:name)*] '(' ... ')'
    for i,(k,v,l) in enumerate(toks):
        if v=='function':
            j=i+1
            while toks[j][1]!='(':
                j+=1
            j+=1
            while toks[j][1]!=')':
                if toks[j][0]=='name': declared.add(toks[j][1])
                j+=1
    bad=set()
    for i,(k,v,l) in enumerate(toks):
        if k!='name' or v in KW: continue
        prev=toks[i-1] if i else ('op','',0)
        nxt=toks[i+1] if i+1<len(toks) else ('op','',0)
        if prev[1] in ('.',':'): continue
        if nxt[1]=='=' and prev[1] in ('{',','): continue  # table keys
        if v not in declared and v not in GLOB:
            bad.add((v,l))
    names=sorted(set(b[0] for b in bad))
    print(p, names if names else "ok")
