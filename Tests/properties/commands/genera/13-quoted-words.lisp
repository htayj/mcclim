(take-results)

(define-command-table fc2-quoted)
(define-command (com-fc2-file :command-table fc2-quoted :name "File")
    ((file 'pathname) (count 'integer))
  (list file count))
(define-command (com-fc2-item :command-table fc2-quoted :name "Item")
    ((item '(member-alist (("red wine" . :red) ("water" . :water)))) (count 'integer))
  (list item count))
(define-command (com-fc2-words :command-table fc2-quoted :name "Words")
    ((words 'string) (count 'integer))
  (list words count))

(defun fc2-file-name (object)
  (if (pathnamep object) (pathname-name object) object))

(dolist (text '("subdir" "sub dir" "\"sub dir\"" "\"subdir\"" "\"sub dir" "sub\"dir" "\"sub dir\"x"))
  (dolist (type '(pathname string (member-alist (("sub dir" . :found) ("subdir" . :joined)))))
    (dolist (delimiters '(() (#\Space)))
      (probe (name-of "accept" (list (if (consp type) (first type) type) text (length delimiters)))
        (multiple-value-bind (object returned-type position)
            (accept-from-string type text :delimiter-gestures delimiters)
          (declare (ignore returned-type))
          (list (fc2-file-name object) position))))))

(dolist (text '("file \"sub dir\" 3" "file sub dir 3" "file subdir 3"
                "item \"red wine\" 3" "item red wine 3" "item \"water\" 3"
                "words \"sub dir\" 3" "words sub dir 3"))
  (probe (name-of "parse" text)
    (mapcar #'fc2-file-name
            (rest (nth-value 0 (accept-from-string '(command :command-table fc2-quoted) text))))))

(dolist (acceptably '(nil t))
  (dolist (delimiters '(() (#\Space)))
    (probe (name-of "present" (list acceptably (length delimiters)))
      (let ((*delimiter-gestures* delimiters))
        (list (let ((text (present-to-string (make-pathname :name "sub dir" :defaults *default-pathname-defaults*)
                                             'pathname :acceptably acceptably)))
                (list (and (plusp (length text)) (eql (char text 0) #\"))
                      (and (search "sub dir" text) t)))
              (present-to-string "sub dir" 'string :acceptably acceptably)
              (present-to-string :red '(member-alist (("red wine" . :red)))
                                 :acceptably acceptably))))))

(take-results)
