(probe
 (accept-from-string 'expression "")
 (accept-from-string 'expression "(")
 (accept-from-string 'expression "(a b)")
 (accept-from-string 'expression ")")
 (accept-from-string '(or expression string) "("))
