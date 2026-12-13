"""Resolve every conflict hunk in the given files by keeping both sides,
the yapi-v2 side first. Safe for append-only files: LogicChecks/main.swift
checks and docs/V2-NOTES.md sections."""
import re,sys
def resolve(path, mode):
    s=open(path).read()
    pat=re.compile(r'<<<<<<< [^\n]*\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n', re.S)
    def rep(m):
        a,b=m.group(1),m.group(2)
        if mode=='tokens':
            out=[]
            for line_a,line_b in zip(a.splitlines(),b.splitlines()):
                ta=line_a.split(); tb=line_b.split()
                merged=ta+[t for t in tb if t not in ta]
                indent=line_a[:len(line_a)-len(line_a.lstrip())]
                out.append(indent+' '.join(merged))
            assert len(a.splitlines())==len(b.splitlines()), path
            return '\n'.join(out)+'\n'
        return b+('\n' if not b.endswith('\n\n') else '')+a  # base first, then ours
    s2=pat.sub(rep,s)
    open(path,'w').write(s2)
for p in sys.argv[1:]: resolve(p,'union')
