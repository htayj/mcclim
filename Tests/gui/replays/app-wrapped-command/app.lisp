(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun input-bottom (pane)
  "The lowest edge of any text in PANE."
  (let ((bottom 0))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (setf bottom (max bottom (bounding-rectangle-max-y record)))
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history pane)))
    bottom))

(define-command (com-long :name t :command-table clim-listener::lisp-commands)
    ((first 'integer :prompt "the first of the three numbers to add")
     (second 'integer :prompt "the second of the three numbers to add")
     (third 'integer :prompt "the third of the three numbers to add"))
  (let ((bottom (round (input-bottom *standard-output*))))
    (fresh-line)
    (format *log* "~&NUMBERS ~D ~D ~D INPUT ~D OUTPUT ~D~%" first second third bottom
            (round (nth-value 1 (stream-cursor-position *standard-output*))))
    (finish-output *log*)
    (format t "The sum is ~D.~%" (+ first second third))))

(clim-listener:run-listener :debugger nil)
