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

(test keys-with-modifiers-run-commands
  (call-with-displayed-drei
   (lambda (pane)
     (flet ((press (name character &rest modifiers)
              (handle-event pane (make-instance 'key-press-event
                                                :sheet pane :key-name name :key-character character
                                                :modifier-state (apply #'make-modifier-state modifiers)))
              (offset (point (view pane)))))
       (setf (gadget-value pane) "one two")
       (is (= 0 (press :a #\a :control)))
       (is (= 3 (press :f #\f :meta)))
       (is (= 3 (press :h #\h :control :meta)))
       (is (= 7 (press :e #\e :control)))
       (is (= 7 (press :lctrl nil :control)))
       (is (= 7 (press :x #\x :control)))
       (is (= 7 (press :lctrl nil :control)))
       (is (= 7 (press :g #\g :control)))
       (is (= 8 (press :h #\h)))
       (is (string= "one twoh" (gadget-value pane)))
       (press :x #\x :control)
       (press :lctrl nil :control)
       (press :h #\h)
       (press :w #\w :control)
       (is (string= "" (gadget-value pane)))))))

(defun bindings-without-arguments ()
  "The keys of Drei's command tables that leave out a required argument of their command."
  (let ((bindings '()) (seen '()))
    (labels ((visit (table gestures)
               (unless (member table seen)
                 (push table seen)
                 (map-over-command-table-keystrokes
                  (lambda (name gesture item)
                    (declare (ignore name))
                    (let ((value (command-menu-item-value item))
                          (gestures (cons gesture gestures)))
                      (case (command-menu-item-type item)
                        (:menu (visit (find-command-table value) gestures))
                        (:command
                         (let* ((command (if (consp value) value (list value)))
                                (parser (gethash (first command) climi::*command-parser-table*)))
                           (when (and parser
                                      (< (length (rest command))
                                         (length (climi::required-args parser))))
                             (push (list (first command) (reverse gestures)) bindings)))))))
                  table :inherited nil)
                 (dolist (parent (command-table-inherit-from table))
                   (visit (find-command-table parent) '())))))
      (dolist (name '(drei:comment-table drei:deletion-table drei:editing-table drei:fill-table
                      drei:case-table drei:indent-table drei:marking-table drei:movement-table
                      drei:search-table drei:info-table drei:self-insert-table drei:view-table
                      drei-lisp-syntax::lisp-table drei-lisp-syntax::pane-lisp-table)
                    bindings)
        (visit (find-command-table name) '())))))

(test keys-give-commands-their-arguments
  (is (equal '() (bindings-without-arguments))))

;;; Tabs

(defclass tabbed-view (drei::tabify-mixin view) ())

(defun drei-width-with-tabs (string start &rest view-options)
  "The width of STRING in a line of Drei from START, and the ones that the stream gives to it and
to a digit."
  (let ((widths '()))
    (climb:with-output-to-drawing-stream (stream :raster :pattern :width 400 :height 20)
      (setf (stream-default-view stream) (apply #'make-instance 'tabbed-view view-options)
            (medium-text-style stream) (make-text-style :sans-serif :roman :normal)
            widths (let ((drei::*line-start* start))
                     (list (drei::calculate-stroke-width string (medium-merged-text-style stream)
                                                         stream start)
                           (text-size stream string)
                           (text-size stream "0")))))
    (values-list widths)))

(test tabs-are-those-of-the-stream
  (dolist (start '(0 5))
    (dolist (string (list (format nil "ab~Cc" #\Tab) (format nil "~C" #\Tab)
                          (format nil "~C~Cii~CW" #\Tab #\Tab #\Tab)))
      (multiple-value-bind (width expected) (drei-width-with-tabs string start)
        (is (< (abs (- width expected)) 1/100) "~S is ~A wide, not ~A" string width expected)))))

(test a-view-can-have-other-tab-stops
  (multiple-value-bind (width expected zero)
      (drei-width-with-tabs (string #\Tab) 5 :tab-space-count 4)
    (declare (ignore expected))
    (is (< (abs (- width (* 4 zero))) 1/100)))
  (is (= 30 (drei-width-with-tabs (string #\Tab) 5 :tab-stops '(30 70))))
  (is (= 70 (drei-width-with-tabs (format nil "~C~C" #\Tab #\Tab) 5 :tab-stops '(30 70)))))

(test tabs-count-from-the-start-of-the-line
  (call-with-displayed-drei
   (lambda (pane)
     (flet ((width-from (start)
              (setf (stream-cursor-position pane) (values start 0))
              (drei::clear-redisplay-information (view pane))
              (drei::display-drei-view-contents pane (view pane))
              (- (drei:offset-to-screen-position pane (view pane) 5) start)))
       (insert-sequence (point (view pane)) (format nil "a~Cbcd" #\Tab))
       (let ((width (width-from 0)))
         (is (< (abs (- width (width-from 5))) 1/100))
         (is (< (abs (- width (width-from 23))) 1/100)))))))
