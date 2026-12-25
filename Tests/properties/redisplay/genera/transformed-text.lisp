(defvar *text-window* nil)

(defun edges (region)
  (multiple-value-list (clim:bounding-rectangle* region)))

(defun probe (name function)
  (clim:window-clear *text-window*)
  (clim:stream-set-cursor-position *text-window* 50 60)
  (funcall function *text-window*)
  (force-output *text-window*)
  (list name
        :history (edges (clim:stream-output-history *text-window*))
        :cursor (multiple-value-list (clim:stream-cursor-position *text-window*))))

(progn
  (setq *text-window* (clim:open-window-stream :left 100 :top 80 :width 400 :height 300))
  (list
   (probe :plain #'(lambda (stream) (write-string "part" stream)))
   (probe :translation
          #'(lambda (stream)
              (clim:with-translation (stream 7 5) (write-string "part" stream))))
   (probe :translation-inside-a-line
          #'(lambda (stream)
              (write-string "ab" stream)
              (clim:with-translation (stream 70 50) (write-string "part" stream))
              (write-string "cd" stream)))
   (probe :scaling
          #'(lambda (stream)
              (clim:with-scaling (stream 2) (write-string "part" stream))))
   (probe :rotation
          #'(lambda (stream)
              (clim:with-rotation (stream (/ pi 2)) (write-string "part" stream))))
   (probe :draw-text
          #'(lambda (stream)
              (clim:with-translation (stream 7 5) (clim:draw-text* stream "part" 50 60))))
   (probe :abandoned
          #'(lambda (stream)
              (catch 'out
                (clim:with-new-output-record (stream)
                  (write-string "part" stream)
                  (throw 'out nil)))
              (write-string "next" stream)))))
