(in-package "ESA")

(sb-int:encapsulate
 'com-extended-command 'note
 (lambda (function &rest arguments)
   (gui-log:note "EXTENDED COMMAND")
   (apply function arguments)))

(example)
