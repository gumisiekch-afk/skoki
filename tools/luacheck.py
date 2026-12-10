import re, sys
KW_OPEN = {"function","if","do","repeat"}
def lex(src):
    i=0; n=len(src); toks=[]; line=1
    while i<n:
        c=src[i]
        if c=='\n': line+=1; i+=1; continue
        if src.startswith('--',i):
            m=re.match(r'--\[(=*)\[',src[i:])
            if m:
                close=']'+m.group(1)+']'; j=src.find(close,i)
                if j<0: raise SyntaxError(f"unclosed long comment line {line}")
                line+=src[i:j].count('\n'); i=j+len(close); continue
            j=src.find('\n',i); i = n if j<0 else j; continue
        m=re.match(r'\[(=*)\[',src[i:])
        if m:
            close=']'+m.group(1)+']'; j=src.find(close,i)
            if j<0: raise SyntaxError(f"unclosed long string line {line}")
            line+=src[i:j].count('\n'); toks.append(('str','',line)); i=j+len(close); continue
        if c in '"\'`':
            j=i+1
            while j<n and src[j]!=c:
                if src[j]=='\\': j+=1
                if src[j]=='\n' and c!='`': raise SyntaxError(f"newline in string line {line}")
                j+=1
            if j>=n: raise SyntaxError(f"unclosed string line {line}")
            toks.append(('str','',line)); i=j+1; continue
        m=re.match(r'[A-Za-z_][A-Za-z0-9_]*',src[i:])
        if m:
            toks.append(('name',m.group(0),line)); i+=len(m.group(0)); continue
        m=re.match(r'0[xX][0-9a-fA-F_]+|\d[\d_]*(\.\d*)?([eE][+-]?\d+)?|\.\d+',src[i:])
        if m:
            toks.append(('num',m.group(0),line)); i+=len(m.group(0)); continue
        for op in ['...','..=','==','~=','<=','>=','+=','-=','*=','/=','..','::','->','//']:
            if src.startswith(op,i):
                toks.append(('op',op,line)); i+=len(op); break
        else:
            if c.isspace(): i+=1; continue
            toks.append(('op',c,line)); i+=1
    return toks
def check(path):
    src=open(path,encoding='utf-8').read()
    toks=lex(src)
    stack=[]
    for k,v,l in toks:
        if k=='name':
            if v in ('function','if','repeat'):
                stack.append((v,l))
            elif v=='do':
                # 'do' after for/while header belongs to them
                if stack and stack[-1][0] in ('for','while') and not stack[-1][2:]:
                    stack[-1]=(stack[-1][0],stack[-1][1],'do')
                else: stack.append(('do',l))
            elif v in ('for','while'):
                stack.append((v,l))
            elif v=='end':
                if not stack: raise SyntaxError(f"{path}: unexpected end line {l}")
                top=stack.pop()
                if top[0] in ('for','while') and top[2:]!=('do',):
                    raise SyntaxError(f"{path}: {top[0]} without do at {top[1]}")
                if top[0]=='repeat': raise SyntaxError(f"{path}: end closes repeat line {l}")
            elif v=='until':
                if not stack or stack[-1][0]!='repeat': raise SyntaxError(f"{path}: bad until line {l}")
                stack.pop()
        elif k=='op' and v in '([{':
            stack.append((v,l))
        elif k=='op' and v in ')]}':
            pair={')':'(',']':'[','}':'{'}[v]
            if not stack or stack[-1][0]!=pair: raise SyntaxError(f"{path}: unbalanced {v} line {l}, top={stack[-1] if stack else None}")
            stack.pop()
    if stack: raise SyntaxError(f"{path}: unclosed {stack[-1]}")
    return toks
if __name__=="__main__":
    ok=True
    for p in sys.argv[1:]:
        try:
            toks=check(p); print("OK ",p)
        except SyntaxError as e:
            ok=False; print("ERR",e)
    sys.exit(0 if ok else 1)
    