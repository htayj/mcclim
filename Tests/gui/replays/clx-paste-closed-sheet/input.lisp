(in-package "GUI-DRIVER")

(defun count-in-log (text)
  (loop with log = (app-log)
        for start = 0 then (1+ found)
        for found = (search text log :start2 start)
        while found
        count t))

(defun exercise ()
  (wait-for-log "PASTE done")
  (when (search "PASTE start" (app-log))
    (assert (= 12 (count-in-log ": 0 errors, terminated,")) ()
            "A paste or a copy of a sheet that is gone failed")
    (assert (= 2 (count-in-log "terminated, text
")) () "An undisturbed paste failed")))
