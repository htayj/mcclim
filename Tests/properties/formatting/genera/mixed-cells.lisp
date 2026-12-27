(defun one-cell-table (stream show-cell)
  (clim:formatting-table (stream)
    (clim:formatting-row (stream)
      (clim:formatting-cell (stream) (funcall show-cell stream)))))

(list
 (probe text-then-box (50 30)
   (one-cell-table s #'(lambda (s) (write-string "a" s) (box s 10 10))))
 (probe box-then-text (50 30)
   (one-cell-table s #'(lambda (s) (box s 10 10) (write-string "a" s)))))
