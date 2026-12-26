;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Drei and the input editor of CLIM use one kill ring.
;;;

(cl:defpackage #:drei-and-clim-user
  (:use #:clim-lisp #:clim #:clim-extensions #:drei-buffer #:drei-base #:drei
        #:drei-kill-ring))

(cl:in-package #:drei-tests)

(def-suite shared-kill-ring-tests :description "The test suite for the kill ring that
Drei shares with CLIM." :in drei-tests)

(in-suite shared-kill-ring-tests)

(test shared-kill-ring.one-symbol
  (is (eq 'clim:*kill-ring* 'drei-kill-ring:*kill-ring*))
  (is (eq 'clim:*kill-ring* (find-symbol "*KILL-RING*" '#:drei-and-clim-user))))

(test shared-kill-ring.both-ways
  (with-drei-environment ()
    (let ((clim:*kill-ring* (make-instance 'climi::kill-ring-history)))
      (kill-ring-standard-push *kill-ring* #(#\a #\b))
      (is (equal "ab" (clim:history-top-element clim:*kill-ring*)))
      (climi::add-kill clim:*kill-ring* "input" nil)
      (is (equal "input" (kill-ring-yank *kill-ring*)))
      (climi::add-kill clim:*kill-ring*
                       (vector #\x (clim:make-noise-string :display-string "noise")
                               (clim:make-accept-result :display-string "17" :object 17
                                                        :type 'integer))
                       nil)
      (is (equal "x17" (kill-ring-yank *kill-ring*)))
      (is (= 40 (kill-ring-max-size *kill-ring*))))))

(test shared-kill-ring.objects
  (with-drei-environment ()
    (let ((ring (make-instance 'kill-ring :max-size 5)))
      (kill-ring-standard-push ring (vector #\a 17 #\b))
      (is (equalp (vector #\a 17 #\b) (kill-ring-yank ring)))
      (setf (append-next-p ring) t)
      (kill-ring-standard-push ring "c")
      (is (equalp (vector #\a 17 #\b #\c) (kill-ring-yank ring)))
      (is (not (append-next-p ring))))))

(test shared-kill-ring.own-ring
  (with-drei-environment ()
    (let ((common clim:*kill-ring*)
          (*kill-ring* (make-instance 'kill-ring :max-size 5)))
      (dotimes (index 7)
        (kill-ring-standard-push *kill-ring* (format nil "~D" index)))
      (is (= 5 (kill-ring-length *kill-ring*)))
      (is (equal "6" (kill-ring-yank *kill-ring*)))
      (is (not (eq common clim:*kill-ring*))))))
