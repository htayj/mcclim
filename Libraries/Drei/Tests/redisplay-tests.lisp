(cl:in-package #:drei-tests)

(def-suite redisplay-tests :description "The test suite for the
display of Drei panes." :in drei-tests)

(in-suite redisplay-tests)

(defclass resized-pane (drei-gadget-pane)
  ((line-counts :initform '() :accessor line-counts))
  (:metaclass modual-class))

(defmethod note-sheet-region-changed :after ((pane resized-pane) &key &allow-other-keys)
  (push (drei::displayed-lines-count (view pane)) (line-counts pane)))

(define-application-frame redisplay-test-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'resized-pane)))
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

(test displayed-cursor-is-recorded
  (call-with-displayed-drei
   (lambda (pane)
     (let ((cursor (drei::point-cursor pane)))
       (insert-sequence (point (view pane)) "hello")
       (with-output-recording-options (pane :record t :draw nil)
         (drei::display-drei-pane *application-frame* pane))
       (is (= 1 (output-record-count cursor)))
       (is (plusp (bounding-rectangle-height cursor)))))))

(test committed-text-is-inserted
  (call-with-displayed-drei
   (lambda (pane)
     (handle-event pane (make-instance 'clime:window-ime-commit-event
                                       :sheet pane :text "hello"))
     (is (string= "hello" (gadget-value pane))))))

(test pane-is-enlarged-after-the-lines-are-displayed
  (call-with-displayed-drei
   (lambda (pane)
     (let ((view (view pane))
           (lines 300)
           (width (bounding-rectangle-width pane)))
       (setf (drei::extend-pane-bottom view) t
             (line-counts pane) '())
       (loop repeat lines do (insert-sequence (point view) (format nil "hello~%")))
       (drei::display-drei-pane *application-frame* pane)
       (is (equal (list (1+ lines)) (remove-duplicates (line-counts pane))))
       (is (<= (bounding-rectangle-max-y view) (bounding-rectangle-height pane)))
       (is (<= width (bounding-rectangle-width pane)))))))
