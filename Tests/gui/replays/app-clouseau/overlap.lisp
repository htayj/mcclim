(defpackage "APP-OVERLAP"
  (:use "CLIM-LISP" "CLIM")
  (:export "REPORT-OVERLAPS"))
(in-package "APP-OVERLAP")

(defvar *log* *trace-output*)

(defun text-records (record)
  (let ((texts '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (push record texts)
                   (map-over-output-records #'visit record))))
      (visit record))
    texts))

(defun overlap-p (record other)
  (with-bounding-rectangle* (left top right bottom) record
    (with-bounding-rectangle* (left* top* right* bottom*) other
      (and (> (- (min right right*) (max left left*)) 2)
           (> (- (min bottom bottom*) (max top top*)) 5)))))

(defun report-overlaps (pane)
  "Log how many pairs of texts in PANE are drawn over each other."
  (loop for (text . others) on (text-records (stream-output-history pane))
        sum (count-if (lambda (other) (overlap-p text other)) others) into overlaps
        finally (format *log* "~&OVERLAPS ~D in ~A~%" overlaps (pane-name pane))
                (finish-output *log*)))
