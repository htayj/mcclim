(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.input-cursor
  :in :mcclim.ledger)

(define-presentation-method present
    (object (type tall-object) stream (view textual-view) &key acceptably)
  (declare (ignore object))
  (when acceptably
    (error "A tall object has no text."))
  (if (output-recording-stream-p stream)
      (draw-rectangle* stream 0 0 10 40)
      (write-string "box" stream)))

(define-application-frame input-cursor-frame ()
  ()
  (:menu-bar nil)
  (:panes (target :application :width 200 :height 200 :scroll-bars nil))
  (:layouts (default target)))

(defun input-cursor-extent (contents position)
  "The top and the height of the cursor at POSITION, and the ascent and the height of a text
line."
  (with-ledger-frame (frame 'input-cursor-frame)
    (let ((pane (find-pane-named frame 'target)))
      (block editing
        (with-input-editing (pane)
          (setf (climi::%stream-rescanning-p pane) nil)
          (if (stringp contents)
              (replace-input pane contents)
              (presentation-replace-input pane contents 'tall-object +textual-view+))
          (setf (climi::%stream-rescanning-p pane) nil
                (stream-insertion-pointer pane) position)
          (redraw-input-buffer pane)
          (let ((cursor (climi::editing-cursor pane)))
            (return-from editing
              (list (nth-value 1 (cursor-position cursor))
                    (climi::cursor-height cursor)
                    (text-style-ascent (medium-text-style pane) pane)
                    (+ (text-style-ascent (medium-text-style pane) pane)
                       (text-style-descent (medium-text-style pane) pane))))))))))

(test ledger.input-cursor
  "The cursor is as high as a line of text, or as the object beside it, which stands on the
baseline with its origin."
  (destructuring-bind (text-top text-height ascent line) (input-cursor-extent "abc" 3)
    (is (= line text-height))
    (loop for position from 0 to 1
          do (destructuring-bind (top height) (subseq (input-cursor-extent 'box position) 0 2)
               (is (= (+ text-top ascent) top))
               (is (<= 40 height 42))))))
