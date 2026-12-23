(in-package "GUI-DRIVER")

(defvar *mismatches* '())

(defun file-bytes (name)
  (with-open-file (in (path name) :element-type '(unsigned-byte 8))
    (let ((bytes (make-array (file-length in) :element-type '(unsigned-byte 8))))
      (read-sequence bytes in)
      bytes)))

(defun compare (reference image)
  (let ((pixels (diff reference image))
        (same-bytes (equalp (file-bytes reference) (file-bytes image))))
    (format t "~&BYTES ~A vs ~A: ~:[different~;identical~]~%" reference image same-bytes)
    (unless (and (zerop pixels) same-bytes)
      (push (list reference image pixels) *mismatches*))))

(defun expose ()
  (let ((cover (uiop:launch-program
                '("xmessage" "-geometry" "492x402+320+70" "cover"))))
    (unwind-protect
         (progn
           (unless (wait-until (lambda () (= (length (visible-windows)) 2)))
             (error "The covering window did not appear"))
           (sleep .3))
      (uiop:terminate-process cover)
      (uiop:wait-process cover))
    (sleep .5)))

(defun undo-button () (click 430 535))
(defun redo-button () (click 715 535))
(defun clear-button () (click 122 531))
(defun undo-menu () (click 64 14 .22) (click 72 45))
(defun redo-menu () (click 64 14 .22) (click 72 76))

(defun check (name action reference)
  (let ((exposed (format nil "~A-exposed" name)))
    (funcall action)
    (away)
    (sleep .7)
    (snap name)
    (expose)
    (snap exposed)
    (compare exposed name)
    (when reference
      (compare reference exposed))))

(defun exercise ()
  (click 110 410)
  (click 30 80)
  (click 12 240)
  (xd "mousemove" "--window" *win* 410 120 "mousedown" 1 "sleep" ".2"
      "mousemove" "--window" *win* 498 184 "sleep" ".1"
      "mousemove" "--window" *win* 660 290 "sleep" ".2" "mouseup" 1)
  (sleep .55)
  (away)
  (snap "drawn")
  (check "undo-button" #'undo-button nil)
  (assert (<= 42500 (diff "drawn" "undo-button-exposed")))
  (check "redo-button" #'redo-button "drawn")
  (check "undo-menu" #'undo-menu "undo-button-exposed")
  (check "redo-menu" #'redo-menu "drawn")
  (check "clear" #'clear-button nil)
  (check "undo-clear" #'undo-button "drawn")
  (click 15 13 .22)
  (click 18 46 .6)
  (when *mismatches*
    (error "Images differ: ~S" *mismatches*)))
