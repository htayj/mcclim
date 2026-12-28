(defun sml-allocate (frame width height)
  "Give the root pane of FRAME this size, as a window of that size would."
  (let ((root (first (sheet-children (frame-top-level-sheet frame)))))
    (clim-silica::resize-sheet root width height)
    (allocate-space root width height)
    (sml-state frame)))

(defun sml-run-allocate (name)
  (let ((frame (make-application-frame name :left 20 :top 20)))
    (unwind-protect
        (list name
              :natural (sml-try (progn (enable-frame frame) (sml-state frame)))
              :at-600x400 (sml-try (sml-allocate frame 600 400))
              :at-600x300 (sml-try (sml-allocate frame 600 300))
              :at-300x150 (sml-try (sml-allocate frame 300 150))
              :at-1100x800 (sml-try (sml-allocate frame 1100 800)))
      (ignore-errors (disown-frame (frame-manager frame) frame)))))

(mapcar #'(lambda (name) (sml-try (sml-run-allocate name)))
        '(sml-ledger sml-ledger-bare sml-heights sml-widths sml-neither sml-heights-bars))
