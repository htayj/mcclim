(defvar *copies* 0)

(defun arc-objects-probe (function root &rest options)
  (setq *copies* 0)
  (let ((arcs '()))
    (list (apply #'run-probe options 50 30
                 (list #'(lambda (s)
                           (apply function root
                                  #'(lambda (node stream) (write-string (string (car node)) stream))
                                  #'(lambda (node)
                                      (mapcar #'(lambda (name) (list name (incf *copies*)))
                                              (cdr (assoc (car node) '((:a :b :c) (:b :d) (:c :d))))))
                                  :stream s
                                  :arc-drawer
                                  #'(lambda (stream from to x1 y1 x2 y2 &rest more)
                                      (declare (ignore more))
                                      (push (list from to) arcs)
                                      (clim:draw-line* stream x1 y1 x2 y2))
                                  options))))
          :arcs (reverse arcs))))

(list
 (arc-objects-probe #'clim:format-graph-from-root '(:a 0))
 (arc-objects-probe #'clim:format-graph-from-root '(:a 0) :merge-duplicates t)
 (arc-objects-probe #'clim:format-graph-from-root '(:a 0) :merge-duplicates t :key #'car)
 (arc-objects-probe #'clim:format-graph-from-roots '((:a 0)) :merge-duplicates t :duplicate-key #'car)
 (arc-objects-probe #'clim:format-graph-from-root '(:a 0) :merge-duplicates t :test #'equal))
