(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.dialogs
  :in :mcclim.ledger)

(defvar *button-pass*)
(defvar *button-cache-value*)
(defvar *drawn-buttons*)
(defvar *executed-button*)

(defun display-ledger-dialog (frame stream)
  (declare (ignore frame))
  (let ((pass *button-pass*))
    (flet ((prompt (name)
             (lambda (stream)
               (push (list name pass) *drawn-buttons*)
               (format stream "~a ~d" name pass))))
      (accept-values-command-button (stream :query-identifier 'default) (prompt :default)
        (setf *executed-button* (list :default pass)))
      (accept-values-command-button (stream :query-identifier 'given
                                            :cache-value *button-cache-value*
                                            :cache-test #'equal)
          (prompt :given)
        (setf *executed-button* (list :given pass))))))

(define-application-frame ledger-dialog-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-dialog-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-dialog)))
  (:layouts (default dialog)))

(test ledger.accept-values-command-button.cache
  "A button is drawn again only when its cache value changes, and always runs the
action of the latest pass."
  (let ((*button-pass* 1)
        (*button-cache-value* (list 1))
        (*drawn-buttons* '())
        (*executed-button* nil))
    (with-ledger-frame (frame 'ledger-dialog-frame)
      (let ((stream (find-pane-named frame 'dialog)))
        (redisplay-frame-pane frame stream :force-p t)
        (is (equal '((:given 1) (:default 1))
                   (remove-duplicates *drawn-buttons* :test #'equal)))
        (let ((displayed (climi::find-av-button 'default stream)))
          (flet ((next-pass (cache-value)
                   (incf *button-pass*)
                   (setf *button-cache-value* cache-value
                         *drawn-buttons* '())
                   (climi::accept-values-resynchronize stream)
                   (remove-duplicates *drawn-buttons* :test #'equal)))
            (is (equal '() (next-pass (list 1))))
            (is (equal '((:given 3)) (next-pass (list 2)))))
          (funcall (climi::av-command-button-action (climi::current-av-button displayed)))
          (is (equal '(:default 3) *executed-button*)))))))

(test ledger.gadget-views-with-equal-colors
  "A view that is made again for each redisplay is the same view if its colors are equal."
  (flet ((view (gray label)
           (make-instance 'push-button-view :background (make-gray-color gray) :label label)))
    (is (climi::equals (view 1/2 "OK") (view 1/2 "OK")))
    (is (not (climi::equals (view 1/2 "OK") (view 1/4 "OK"))))
    (is (not (climi::equals (view 1/2 "OK") (view 1/2 "Ok"))))))
