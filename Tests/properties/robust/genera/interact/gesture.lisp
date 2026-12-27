(interact-start-job
 '(let ((canvas (interact-pane 'canvas)))
    (push (list :handler clim:*pointer-button-press-handler*) *interact-log*)
    (loop
      (multiple-value-bind (gesture flag)
          (clim:read-gesture :stream canvas :timeout 120)
        (push (if (characterp gesture)
                  (list :character gesture flag)
                  (list :event (type-of gesture) flag))
              *interact-log*)
        (when (or (null gesture) (eql gesture #\q))
          (return :end))))))
