(defpackage #:display-keeps-place
  (:use #:clim #:clim-lisp))

(in-package #:display-keeps-place)

(define-application-frame display-keeps-place ()
  ((lines :initform 60 :accessor lines))
  (:menu-bar nil)
  (:panes (plain :application :display-function 'display-lines :end-of-page-action :allow)
          (incremental :application :display-function 'display-lines :incremental-redisplay t
                                    :end-of-page-action :allow)
          (interactor :interactor))
  (:layouts (default (vertically (:width 500 :height 450)
                       (150 plain)
                       (150 incremental)
                       (150 interactor)))))

(defun display-lines (frame pane)
  (dotimes (line (lines frame))
    (updating-output (pane :unique-id line :cache-value line)
      (format pane "line ~D~%" line))))

(defun top (frame name)
  (round (nth-value 1 (window-viewport-position (find-pane-named frame name)))))

(defmethod read-frame-command :before ((frame display-keeps-place) &key &allow-other-keys)
  (gui-log:note "TOPS of ~D lines: ~D ~D" (lines frame) (top frame 'plain) (top frame 'incremental))
  (gui-log:note "The interactor ~:[shows its beginning~;was scrolled~]"
                (plusp (top frame 'interactor))))

(define-display-keeps-place-command (com-more :name t) ()
  (gui-log:note "The reader is at ~D ~D"
                (top *application-frame* 'plain) (top *application-frame* 'incremental))
  (incf (lines *application-frame*)))

(define-display-keeps-place-command (com-tell :name t) ()
  (format *query-io* "~{told ~D~%~}" (loop for index below 30 collect index)))

(define-display-keeps-place-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'display-keeps-place))
