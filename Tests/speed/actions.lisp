(in-package "CLIM-SPEED")

;;; Frames

(defun call-with-frame (function name &rest initargs)
  (let* ((manager (find-frame-manager :port *port*))
         (frame (apply #'make-application-frame name :frame-manager manager initargs))
         (*application-frame* frame))
    (unwind-protect
         (progn (enable-frame frame)
                (redisplay-frame-panes frame :force-p t)
                (settle)
                (funcall function frame))
      (destroy-frame frame)
      (settle))))

(defmacro with-frame ((frame name &rest initargs) &body body)
  `(call-with-frame (lambda (,frame) (declare (ignorable ,frame)) ,@body) ,name ,@initargs))

(defun show-frame (frame)
  "What the command loop does after each command."
  (redisplay-frame-panes frame)
  (map-over-sheets (lambda (sheet)
                     (when (typep sheet 'clim-stream-pane)
                       (force-output sheet)))
                   (frame-top-level-sheet frame)))

(define-application-frame speed-pane ()
  ((display :initarg :display :initform nil :reader speed-display)
   (rows :initarg :rows :initform '() :accessor speed-rows))
  (:menu-bar nil)
  (:panes (output :application :scroll-bars :both :display-function 'display-output
                               :end-of-line-action :allow :end-of-page-action :allow)
          (incremental :application :scroll-bars :both :display-function 'display-output
                                    :incremental-redisplay t :display-time :command-loop
                                    :end-of-line-action :allow :end-of-page-action :allow))
  (:layouts (default output)
            (incremental incremental))
  (:geometry :width 800 :height 600))

(defun display-output (frame pane)
  (when (speed-display frame)
    (funcall (speed-display frame) frame pane)))

(define-application-frame speed-command () ()
  (:menu-bar t)
  (:panes (output :application :display-function 'display-names)
          (list :application :display-function 'display-names)
          (interactor :interactor))
  (:layouts (default (vertically ()
                       (2/3 (horizontally () (2/3 output) (1/3 list)))
                       (1/3 interactor))))
  (:geometry :width 800 :height 600))

(define-speed-command-command (com-say :name t :menu t) ((words 'string) (times 'integer))
  (format *standard-output* "~A ~D" words times))

(define-speed-command-command (com-show :name t :menu t) ((times 'integer))
  (format *standard-output* "~D" times))

(defun display-names (frame pane)
  (declare (ignore frame))
  (dotimes (index 20)
    (format pane "name ~D~%" index)))

(make-command-table 'speed-menu :errorp nil
                    :menu (loop for index below 10
                                collect (list (format nil "Item ~D" index) :command '(com-show 1))))

(make-command-table 'speed-menu-bar :errorp nil :menu '(("Items" :menu speed-menu)))

(define-application-frame speed-menus () ()
  (:menu-bar speed-menu-bar)
  (:pane (make-pane 'application-pane))
  (:geometry :width 800 :height 600))

(define-application-frame speed-gadgets () ()
  (:menu-bar nil)
  (:pane
   (vertically ()
     (tabling ()
       (list (labelling (:label "Name") (make-pane :text-field :value "a name"))
             (labelling (:label "Size") (make-pane :slider :min-value 0 :max-value 10
                                                           :value 5)))
       (list (make-pane :push-button :label "One") (make-pane :push-button :label "Two"))
       (list (make-pane :toggle-button :label "Three") (make-pane :toggle-button :label "Four"))
       (list (make-pane :option-pane :items '("red" "green" "blue") :value "red")
             (make-pane :push-button :label "Five")))
     (scrolling (:height 150)
       (make-pane :list-pane :items (loop for index below 100
                                          collect (format nil "item ~D" index)))))))

(define-application-frame speed-editor () ()
  (:menu-bar nil)
  (:panes (editor :text-editor :value (text-of-lines 1000) :nlines 30 :ncolumns 60))
  (:layouts (default editor)))

;;; Contents

(defun text-of-lines (count)
  (format nil "~{~A~^~%~}" (loop for index below count
                                 collect (format nil "line ~4,'0D of the text" index))))

(defun write-lines (pane count)
  (dotimes (index count)
    (format pane "line ~D has some words to be read by those who scroll~%" index)))

(define-presentation-type speed-item ())

(defun display-items (frame pane)
  "10,000 presentations, 100 in a row."
  (declare (ignore frame))
  (dotimes (index 10000)
    (multiple-value-bind (row column) (floor index 100)
      (with-output-as-presentation (pane index 'speed-item :single-box t)
        (draw-rectangle* pane (* 7 column) (* 5 row) (+ (* 7 column) 5) (+ (* 5 row) 3)
                         :ink +blue+)))))

(defun display-rows (frame pane)
  "A table. Each row is kept while its cache value stays."
  (formatting-table (pane :x-spacing 10)
    (dolist (row (speed-rows frame))
      (updating-output (pane :unique-id (car row) :cache-value (cdr row) :id-test #'eql
                             :cache-test #'equal)
        (display-row row pane)))))

(defun display-row (row pane)
  (destructuring-bind (number . name) row
    (formatting-row (pane)
      (formatting-cell (pane :align-x :right) (format pane "~D" number))
      (formatting-cell (pane) (write-string name pane))
      (formatting-cell (pane) (format pane "~D" (* number number)))
      (formatting-cell (pane) (draw-rectangle* pane 0 0 (+ 5 (mod number 40)) 8 :ink +red+)))))

(defun display-table (pane count)
  (formatting-table (pane :x-spacing 10)
    (dotimes (number count)
      (display-row (cons number "a name") pane))))

(defun make-rows (count)
  (loop for number below count collect (cons number "a name")))

(defun draw-shapes (pane)
  (dotimes (index 400)
    (multiple-value-bind (row column) (floor index 25)
      (let ((x (* 30 column)) (y (* 30 row)))
        (ecase (mod index 5)
          (0 (draw-rectangle* pane x y (+ x 25) (+ y 25) :ink +orange+))
          (1 (draw-ellipse* pane (+ x 13) (+ y 13) 12 0 0 8 :ink +dark-green+))
          (2 (draw-line* pane x y (+ x 25) (+ y 20) :line-thickness 3))
          (3 (draw-polygon* pane (list x y (+ x 25) (+ y 5) (+ x 10) (+ y 25))
                            :ink (compose-in +purple+ (make-opacity 0.5))))
          (4 (draw-circle* pane (+ x 13) (+ y 13) 11 :filled nil :line-dashes t)))))))

(defun display-graph (pane)
  (format-graph-from-roots '(1)
                           (lambda (node stream) (format stream "node ~D" node))
                           (lambda (node)
                             (when (< node 64) (list (* 2 node) (1+ (* 2 node)))))
                           :stream pane))

(defun display-lines (frame pane)
  (declare (ignore frame))
  (write-lines pane 1000))

(defun display-many-rows (frame pane)
  (declare (ignore frame))
  (display-table pane 1000))

(defun display-shapes (frame pane)
  (declare (ignore frame))
  (draw-shapes pane))

(defun rewrite (pane function)
  "Clear PANE and write to it as a display function does."
  (window-clear pane)
  (funcall function pane)
  (finish-output pane))

(defun scroll-to (pane y)
  (scroll-extent pane 0 y))

(defun repaint (sheet region)
  (dispatch-repaint sheet region))

;;; Windows

(define-action "Open and close a window" (:repetitions 4)
  (repeat ()
    (with-frame (frame 'speed-command))))

(define-action "Open and close a window of gadgets" (:repetitions 6)
  (repeat ()
    (with-frame (frame 'speed-gadgets))))

(define-action "Resize a window" (:repetitions 10)
  (with-frame (frame 'speed-command)
    (repeat (index)
      (if (evenp index)
          (resize-sheet (frame-top-level-sheet frame) 1000 700)
          (resize-sheet (frame-top-level-sheet frame) 800 600)))))

(defun open-menu (frame count)
  (menu-choose (loop for index below count collect (format nil "item ~D" index))
               :associated-window (find-pane-named frame 'output)))

(define-action "Open a menu of 5 items" (:repetitions 8)
  (with-frame (frame 'speed-command)
    (repeat ()
      (open-menu frame 5))))

(define-action "Open a menu of 40 items" (:repetitions 8)
  (with-frame (frame 'speed-command)
    (repeat ()
      (open-menu frame 40))))

(define-action "Open and close a menu of the menu bar" (:repetitions 8)
  (with-frame (frame 'speed-menus)
    (let ((button (first (sheet-children (climi::frame-menu-bar-pane frame)))))
      (repeat ()
        (climi::arm-gadget button)
        (settle)
        (climi::disarm-gadget button)
        (settle)))))

(defvar *when-menu-shown* nil)

(defmethod handle-event :after ((sheet climi::menu-unmanaged-top-level-sheet-pane)
                                (event window-repaint-event))
  "Nobody is there to close the menu. It counts only when the window system has shown it."
  (when *when-menu-shown*
    (funcall *when-menu-shown*))
  (climi::map-over-sheets (lambda (pane)
                            (when (typep pane 'climi::menu-pane)
                              (queue-event pane (make-key-press pane :escape #\Escape))))
                          sheet))

(defun make-key-press (sheet name character)
  (make-instance 'key-press-event :sheet sheet :key-name name :key-character character
                                  :modifier-state 0))

;;; Output

(define-action "Write 200 lines, one at a time" (:repetitions 2)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (rewrite pane (lambda (pane) (write-lines pane 200)))))))

(define-action "Add a line to a log and scroll" (:repetitions 20)
  (with-frame (frame 'speed-pane :display 'display-lines)
    (let ((pane (find-pane-named frame 'output)))
      (setf (stream-end-of-page-action pane) :scroll)
      (repeat (index)
        (format pane "~&another line, number ~D~%" index)
        (finish-output pane)))))

;;; The processes flush the same pane after each line, so they compete for the flush.
(defun write-in-processes (pane writers lines)
  (let* ((frame *application-frame*)
         (threads (loop repeat writers
                        collect (sb-thread:make-thread
                                 (lambda ()
                                   (handler-case
                                       (let ((*application-frame* frame))
                                         (dotimes (index (floor lines writers) :done)
                                           (format pane "line ~D of one of the writers~%" index)
                                           (finish-output pane)))
                                     (error (condition) condition)))))))
    (dolist (thread threads)
      (let ((result (sb-thread:join-thread thread)))
        (unless (eq result :done) (error result))))))

(defun measure-writers (writers)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat ()
        (window-clear pane)
        (write-in-processes pane writers 240)))))

(define-action "Flush 240 lines, one writer" (:repetitions 5 :only-by-name-p t)
  (measure-writers 1))

(define-action "Flush 240 lines, three writers" (:repetitions 5 :only-by-name-p t)
  (measure-writers 3))

(define-action "Show a table of 1000 rows" (:repetitions 2)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (rewrite pane (lambda (pane) (display-table pane 1000)))))))

(define-action "Show a graph of 127 nodes" (:repetitions 5)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (rewrite pane #'display-graph)))))

(define-action "Draw 400 shapes" (:repetitions 8)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (rewrite pane #'draw-shapes)))))

;;; Scrolling and repainting

(define-action "Scroll by a line, five times" (:repetitions 10)
  (with-frame (frame 'speed-pane :display 'display-lines)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index)
        (dotimes (step 5)
          (scroll-to pane (* 20 (+ step (* 5 index))))
          (settle))))))

(define-action "Scroll by a page, five times" (:repetitions 8)
  (with-frame (frame 'speed-pane :display 'display-lines)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index)
        (dotimes (step 5)
          (scroll-to pane (* 580 (mod (+ step (* 5 index)) 13)))
          (settle))))))

(define-action "Turn the wheel, five steps" (:repetitions 10)
  (with-frame (frame 'speed-pane :display 'display-lines)
    (let ((pane (find-pane-named frame 'output)))
      (repeat ()
        (dotimes (step 5)
          (climi::scroll-sheet pane 0 1)
          (settle))))))

(define-action "Scroll a table by a page" (:repetitions 12)
  (with-frame (frame 'speed-pane :display 'display-many-rows)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index) (scroll-to pane (* 580 (mod index 10)))))))

(define-action "Repaint a window of shapes" (:repetitions 20)
  (with-frame (frame 'speed-pane :display 'display-shapes)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (repaint pane +everywhere+)))))

(define-action "Repaint a strip over 10,000 presentations" (:repetitions 12)
  (with-frame (frame 'speed-pane :display 'display-items)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index)
        (let ((y (* 10 (mod index 40))))
          (repaint pane (make-rectangle* 0 y 700 (+ y 20))))))))

(define-action "Replay 400 shapes for a program" (:repetitions 12)
  (with-frame (frame 'speed-pane :display 'display-shapes)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (replay (stream-output-history pane) pane)))))

(define-action "Clear 200 small areas" (:repetitions 12)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat ()
        (dotimes (index 200)
          (multiple-value-bind (row column) (floor index 20)
            (let ((x (* 30 column)) (y (* 30 row)))
              (medium-clear-area pane x y (+ x 20) (+ y 20)))))))))

(define-action "Copy 200 small areas" (:repetitions 12)
  (with-frame (frame 'speed-pane :display 'display-shapes)
    (let ((pane (find-pane-named frame 'output)))
      (repeat ()
        (dotimes (index 200)
          (multiple-value-bind (row column) (floor index 20)
            (let ((x (* 30 column)) (y (* 30 row)))
              (copy-area pane x y 20 20 (+ x 5) (+ y 5)))))))))

;;; Pointer

(defun move-pointer (pane x y)
  "Move the pointer of the server, as the handler of a motion asks for its place."
  (climi::set-sheet-pointer-position pane (port-pointer (port pane)) x y)
  (finish-requests)
  (loop while (read-gesture :stream pane :timeout 0)))

(define-action "Move the pointer over 10,000 presentations" (:repetitions 8)
  (with-frame (frame 'speed-pane :display 'display-items)
    (let ((pane (find-pane-named frame 'output)))
      (with-input-context ('speed-item) ()
          (repeat (index)
            (dotimes (step 5)
              (move-pointer pane (+ 3 (* 7 (mod (+ (* 5 index) step) 90)))
                            (+ 2 (* 5 (mod index 80))))))
        (t nil))
      (assert (climi::frame-highlited-presentation frame)))))

(define-action "Find what 100 clicks mean among 10,000" (:repetitions 10)
  (with-frame (frame 'speed-pane :display 'display-items)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index)
        (dotimes (click 100)
          (let ((x (+ 3 (* 7 (mod (+ click index) 90)))) (y (+ 2 (* 5 (mod click 80)))))
            (assert (find-innermost-applicable-presentation
                     '((speed-item)) pane x y :frame frame))))))))

;;; Typing

(defun type-into (pane count first-text position &optional message)
  "Type COUNT keys, one in each repetition, into an editor that holds FIRST-TEXT. The body of
WITH-INPUT-EDITING starts again after each key. MESSAGE stands below the text."
  (let ((index nil))
    (with-input-editing (pane)
      (unless index
        (replace-input pane first-text :rescan nil)
        (setf (stream-insertion-pointer pane) position)
        (setf index -1))
      (when message
        (with-input-editor-typeout (pane :erase t)
          (write-string message pane)))
      (loop
        (loop while (read-gesture :stream pane :timeout 0))
        (when (>= index 0)
          (end-repetition index))
        (incf index)
        (when (= index count)
          (return-from type-into))
        (settle)
        (begin-repetition index)
        (queue-event pane (make-key-press pane :a #\a))))))

(define-action "Type a key in the middle of 1000 lines" (:repetitions 6)
  (with-frame (frame 'speed-pane)
    (type-into (find-pane-named frame 'output) (wanted-repetitions) (text-of-lines 1000)
               11000)))

(define-action "Type a key at the end of 1000 lines" (:repetitions 6)
  (with-frame (frame 'speed-pane)
    (let ((text (text-of-lines 1000)))
      (type-into (find-pane-named frame 'output) (wanted-repetitions) text (length text)))))

(define-action "Type a key in a text editor of 1000 lines" (:repetitions 6)
  (with-frame (frame 'speed-editor)
    (let ((editor (find-pane-named frame 'editor)))
      (repeat ()
        (handle-event editor (make-key-press editor :a #\a))))))

(define-action "Type a key while a message stands" (:repetitions 12)
  (with-frame (frame 'speed-pane)
    (type-into (find-pane-named frame 'output) (wanted-repetitions) "text" 4
               (format nil "The input is not a number between one and a hundred.~%~
                            Correct the line, or press a key to leave it."))))

(define-action "Type a wrong number and correct it" (:repetitions 8)
  (with-frame (frame 'speed-command)
    (let ((pane (find-pane-named frame 'interactor)))
      (repeat ()
        (loop for (name character) in '((:1 #\1) (:x #\x) (:return #\Return)
                                        (:backspace #\Backspace) (:return #\Return))
              do (queue-event pane (make-key-press pane name character)))
        (assert (eql 1 (accept 'integer :stream pane :prompt nil)))
        (terpri pane)))))

(define-action "Type a command with two arguments" (:repetitions 5)
  (with-frame (frame 'speed-command)
    (let ((pane (find-pane-named frame 'interactor)))
      (repeat ()
        (loop for character across (format nil "Say hello 12~%")
              do (queue-event pane (if (char= character #\Newline)
                                       (make-key-press pane :return #\Return)
                                       (make-key-press pane (alexandria:make-keyword
                                                             (string character))
                                                       character))))
        (assert (equal (read-command 'speed-command :stream pane) '(com-say "hello" 12)))
        (terpri pane)))))

;;; Redisplay

(defmacro with-rows ((frame layout count) &body body)
  `(with-frame (,frame 'speed-pane :display 'display-rows :rows (make-rows ,count))
     (setf (frame-current-layout ,frame) ,layout)
     (redisplay-frame-panes ,frame :force-p t)
     (settle)
     ,@body))

(define-action "Redisplay 300 rows, nothing changed" (:repetitions 6)
  (with-rows (frame 'incremental 300)
    (repeat () (show-frame frame))))

(define-action "Redisplay 300 rows, one changed" (:repetitions 6)
  (with-rows (frame 'incremental 300)
    (repeat (index)
      (setf (speed-rows frame)
            (substitute (cons 10 (if (evenp index) "other" "a name")) 10
                        (speed-rows frame) :key #'car))
      (show-frame frame))))

(define-action "Redisplay 300 rows, one new in front" (:repetitions 6)
  (with-rows (frame 'incremental 300)
    (repeat (index)
      (push (cons (+ 1000 index) "a name") (speed-rows frame))
      (show-frame frame))))
