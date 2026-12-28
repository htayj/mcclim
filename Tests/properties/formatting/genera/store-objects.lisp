(defun node-objects (record)
  (let ((found '()))
    (labels ((visit (record)
               (when (typep record 'clim:graph-node-output-record)
                 (push (handler-case (clim:graph-node-object record)
                         (error (condition) (list :error (type-of condition))))
                       found))
               (when (clim:output-record-p record)
                 (clim:map-over-output-records #'visit record))))
      (visit record))
    (reverse found)))

(defun store-objects-probe (function root &rest options)
  (let ((drawn '()) (record nil))
    (list (apply #'run-probe options 50 30
                 (list #'(lambda (s)
                           (setq record
                                 (apply function root
                                        #'(lambda (node stream) (write-string (string node) stream))
                                        #'(lambda (node) (cdr (assoc node '((:a :b :c)))))
                                        :stream s
                                        :arc-drawer
                                        #'(lambda (stream from to x1 y1 x2 y2 &rest options)
                                            (declare (ignore options))
                                            (push (handler-case (list (clim:graph-node-object from)
                                                                      (clim:graph-node-object to))
                                                    (error (condition) (type-of condition)))
                                                  drawn)
                                            (clim:draw-line* stream x1 y1 x2 y2))
                                        options)))))
          :returned (type-of record)
          :seen-by-the-arc-drawer (reverse drawn)
          :afterwards (node-objects (clim:stream-output-history (canvas))))))

(list
 (store-objects-probe #'clim:format-graph-from-root :a)
 (store-objects-probe #'clim:format-graph-from-root :a :store-objects t)
 (store-objects-probe #'clim:format-graph-from-root :a :store-objects nil)
 (store-objects-probe #'clim:format-graph-from-roots '(:a) :store-objects nil))
