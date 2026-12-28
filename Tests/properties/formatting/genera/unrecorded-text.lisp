(defun written (stream record draw order)
  (flet ((text (s) (write-string "ag" s)))
    (ecase order
      (:inside
       (clim:with-output-recording-options (stream :record record :draw draw)
         (clim:with-text-size (stream :very-large) (text stream))))
      (:outside
       (clim:with-text-size (stream :very-large)
         (clim:with-output-recording-options (stream :record record :draw draw)
           (text stream)))))
    (force-output stream))
  (let ((after (multiple-value-list (clim:stream-cursor-position stream))))
    (write-string "z" stream)
    after))

(defmacro written-probe (name record draw order)
  `(let ((after nil))
     (append (probe ,name (50 30)
               (write-string "x" s)
               (setq after (written s ,record ,draw ,order)))
             (list :after-the-text after))))

(list
 (written-probe recorded-and-drawn-inside t t :inside)
 (written-probe recorded-and-drawn-outside t t :outside)
 (written-probe only-recorded-inside t nil :inside)
 (written-probe only-recorded-outside t nil :outside)
 (written-probe only-drawn-inside nil t :inside)
 (written-probe only-drawn-outside nil t :outside)
 (written-probe neither-inside nil nil :inside)
 (written-probe neither-outside nil nil :outside))
