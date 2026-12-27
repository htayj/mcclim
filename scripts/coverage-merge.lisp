(load (merge-pathnames "setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defun coverage-of-processes (directory)
  "A table from the names of the files, relative to the checkout, to the paths of their
expressions and a bit for each that is 1 if one of the processes ran it."
  (let ((table (make-hash-table :test #'equal)))
    (dolist (part (directory (merge-pathnames "*.part" directory)) table)
      (loop for (file paths . bits) in (with-standard-io-syntax (uiop:read-file-form part))
            for name = (uiop:native-namestring (uiop:enough-pathname file *root*))
            for known = (gethash name table)
            do (cond ((null known)
                      (setf (gethash name table) (cons paths (copy-seq bits))))
                     ((equalp (car known) paths)
                      (bit-ior (cdr known) bits (cdr known)))
                     (t
                      (error "~A was compiled from two different sources" name)))))))

(let* ((directory (uiop:ensure-directory-pathname (uiop:getenv "MCCLIM_COVERAGE_PROCESSES")))
       (table (coverage-of-processes directory)))
  (with-open-file (stream (uiop:getenv "MCCLIM_COVERAGE_PART")
                          :direction :output :if-exists :supersede)
    (with-standard-io-syntax
      (prin1 (loop for name being the hash-keys of table using (hash-value value)
                   collect (cons name value))
             stream)))
  (format t "~&Coverage of ~D processes, ~D more left nothing~%"
          (length (directory (merge-pathnames "*.ended" directory)))
          (length (directory (merge-pathnames "*.started" directory))))
  (end-run t))
