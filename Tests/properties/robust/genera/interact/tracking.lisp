(interact-start-job
 '(let ((canvas (interact-pane 'canvas)))
    (block track
      (clim:tracking-pointer (canvas :multiple-window t)
        (:pointer-motion (window x y)
         (push (list :motion (type-of window)
                     x y)
               *interact-log*))
        (:pointer-button-press (event)
         (return-from track (type-of (clim:event-sheet event))))))))
