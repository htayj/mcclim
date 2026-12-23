(princ "one") (terpri) (princ "two \"quoted\"")
(values 1 -1.5 1.5d0 2/3 "a\"b\\c" #\A #\Newline 'clim:rectangle 'foo :key '|mixed Case| nil t
        '(1 . 2) #(1 2) clim:+identity-transformation+
        (multiple-value-list (clim:bounding-rectangle* (clim:make-rectangle* 0 0 10 20))))
