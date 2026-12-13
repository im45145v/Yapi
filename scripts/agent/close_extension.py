"""Resolve conflict hunks where both sides append a new `extension Copy {`
block at the end of Copy.swift and share one closing brace: keeps ours,
closes it, then keeps theirs."""
import re, sys
p = sys.argv[1]; s = open(p).read()
pat = re.compile(r'<<<<<<< [^\n]*\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n', re.S)
n = len(pat.findall(s))
s = pat.sub(lambda m: m.group(1).rstrip('\n') + '\n}\n\n' + m.group(2), s)
open(p, 'w').write(s)
print("resolved", n, "braces", s.count('{') - s.count('}'))
