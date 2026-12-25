(cl:in-package #:drei-tests)

(def-suite redisplay-tests :description "The test suite for the
display of Drei panes." :in drei-tests)

(in-suite redisplay-tests)

(define-application-frame redisplay-test-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'drei-gadget-pane)))
  (:layouts (default (scrolling (:width 300 :height 200) editor))))

(defun call-with-displayed-drei (continuation)
  (let* ((port (find-port :server-path '(:null)))
         (manager (find-frame-manager :port port))
         (frame (make-application-frame 'redisplay-test-frame :frame-manager manager))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall continuation (find-pane-named frame 'editor)))
      (destroy-frame frame)
      (destroy-port port))))

(test committed-text-is-inserted
  (call-with-displayed-drei
   (lambda (pane)
     (handle-event pane (make-instance 'clime:window-ime-commit-event
                                       :sheet pane :text "hello"))
     (is (string= "hello" (gadget-value pane))))))
