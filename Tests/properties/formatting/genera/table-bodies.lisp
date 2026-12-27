(defvar *places* '())

(defun note (stream place)
  (push (list place (multiple-value-list (clim:stream-cursor-position stream))) *places*))

(defun table-of (stream rows show-cell)
  "A table with a row for each list of ROWS, with the cursor in each body and after it."
  (note stream :before)
  (clim:formatting-table (stream)
    (note stream :table)
    (dolist (row rows)
      (clim:formatting-row (stream)
        (note stream :row)
        (dolist (cell row)
          (clim:formatting-cell (stream)
            (note stream (list :cell cell))
            (funcall show-cell stream cell))
          (note stream (list :after-cell cell))))
      (note stream :after-row)))
  (note stream :after))

(defun run-table (name function)
  (setq *places* '())
  (let ((result (run-probe name 50 30 function)))
    (list result :places (reverse *places*))))

(flet ((show (stream cell) (write-string cell stream)))
  (list
   (run-table :one-cell
              #'(lambda (s) (table-of s '(("a")) #'show)))
   (run-table :two-rows-of-two-cells
              #'(lambda (s) (table-of s '(("a" "bbb") ("cc" "d")) #'show)))
   (run-table :table-in-a-cell
              #'(lambda (s)
                  (table-of s '(("a" "inner"))
                            #'(lambda (s cell)
                                (if (string= cell "inner")
                                    (table-of s '(("x" "y") ("z" "w")) #'show)
                                    (show s cell))))))))
