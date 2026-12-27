(in-package "CLIM-DEMO.LEDGER")

(defmethod execute-frame-command :around ((frame ledger) command)
  (unwind-protect (call-next-method)
    (gui-log:note "AFTER ~A: ~D ENTRIES, TOTAL ~,2F, SHOWING ~S, LAYOUT ~A"
                  (first command) (length (entries frame)) (total (entries frame))
                  (filter frame) (frame-current-layout frame))))

(let* ((file (merge-pathnames "ledger-replay.data" (uiop:temporary-directory)))
       (*default-pathname-defaults* (uiop:temporary-directory)))
  (when (probe-file file) (delete-file file))
  (run)
  (gui-log:note "FILE HAS ~D ENTRIES" (if (probe-file file) (length (load-entries file)) -1))
  (when (probe-file file) (delete-file file)))
