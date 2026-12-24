(interact-start-job
 '(let ((stream (interact-pane 'interactor)))
   (clim:window-clear stream)
   (let* ((start (multiple-value-list (clim:stream-cursor-position stream)))
          (value (clim:accept 'integer :stream stream
                              :prompt "the first of the three numbers that are to be added when the command runs, which is a long prompt that needs several lines"))
          (after (multiple-value-list (clim:stream-cursor-position stream))))
     (fresh-line stream)
     (list :value value :start start :after after
           :fresh-line (multiple-value-list (clim:stream-cursor-position stream))
           :history (multiple-value-list
                      (clim:bounding-rectangle* (clim:stream-output-history stream)))
           :line-height (clim:stream-line-height stream)
           :width (clim:bounding-rectangle-width (clim:sheet-region stream))))))
