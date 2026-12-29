(in-package "GUI-DRIVER")

(defun questions ()
  (loop for line in (uiop:split-string (app-log) :separator '(#\Newline))
        for end = (search " questions" line)
        when end
          collect (parse-integer line :start (1+ (or (position #\Space line :end end :from-end t) -1))
                                      :end end)))

(defun exercise ()
  (xd "windowfocus" *win*)
  (wait-for-log "ready")
  (move 80 180 .2)
  (settle)
  ;; The presentation under the pointer is a new one after each redisplay. One that was forced
  ;; leaves nothing highlighted.
  (loop for highlighted in '("1" "2" "nothing" "4")
        for version from 1
        do (key "space")
           (wait-for-log (format nil "version ~D, highlighted ~A" version highlighted)))
  (assert (every (lambda (questions) (<= questions 2)) (questions)) ()
          "The pointer was asked for more often than for one pane: ~S" (questions)))
