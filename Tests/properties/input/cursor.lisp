(cl:in-package #:clim-properties)

;;; The height of the input cursor. An input is a list of lines, and a line is a list
;;; of pieces: (:TEXT count), (:SMALL count) and (:LARGE count) are letters in three
;;; sizes, (:BOX height) is an object.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-box ()))

(define-presentation-method present
    (object (type input-box) stream (view textual-view) &key acceptably)
  (when acceptably
    (error "A box has no text."))
  (if (output-recording-stream-p stream)
      (draw-rectangle* stream 0 0 8 object)
      (write-string "box" stream)))

(defun input-piece-items (piece)
  (destructuring-bind (kind size) piece
    (flet ((noise (text-size)
             (list (make-noise-string :display-string (make-string size :initial-element #\x)
                                      :text-style (list nil nil text-size)))))
      (ecase kind
        (:text (make-list size :initial-element #\x))
        (:small (noise :tiny))
        (:large (noise 30))
        (:box (list (make-instance 'climi::accept-result
                                   :object size :type 'input-box :view +textual-view+
                                   :items "box" :string "box" :atomic t :acceptable-p nil
                                   :for-context-type 'input-box :query-identifier nil)))))))

(defun input-line-items (lines)
  (loop for (line . more) on lines
        append (alexandria:mappend #'input-piece-items line)
        when more
          collect #\Newline))

(defstruct (input-chunk (:constructor make-input-chunk (start end left top bottom)))
  start end left top bottom)

(defun input-chunk-middle (chunk)
  (/ (+ (input-chunk-top chunk) (input-chunk-bottom chunk)) 2))

(defun input-visual-lines (record)
  "The chunks of each line that is seen. A line starts after a newline, or where the
text goes back to the left."
  (let ((lines '())
        (previous nil))
    (climi::map-over-text-records
     (lambda (item start end index)
       (declare (ignore start end))
       (with-bounding-rectangle* (x1 y1 x2 y2) item
         (declare (ignore x2))
         (let ((chunk (make-input-chunk index (+ index (climi::output-record-line-length item))
                                        x1 y1 y2)))
           (if (and previous
                    (= index (input-chunk-end previous))
                    (< (input-chunk-left previous) x1))
               (push chunk (first lines))
               (push (list chunk) lines))
           (setf previous chunk))))
     record)
    lines))

(defun input-cursor-fits-p (line lines top bottom text-height)
  "Is a cursor from TOP to BOTTOM as high as LINE and the text of the cursor, and clear
of the middle of the other lines?
LINE is NIL when there is nothing on the line of the cursor."
  (let ((line-top (reduce #'min line :key #'input-chunk-top :initial-value (+ top 2)))
        (line-bottom (reduce #'max line :key #'input-chunk-bottom
                                        :initial-value (- bottom 2))))
    (and (<= (- top 2) line-top)
         (<= line-bottom (+ bottom 2))
         (<= text-height (+ (- bottom top) 1/100))
         (<= (- bottom top) (+ 2 text-height (if line (- line-bottom line-top) 0)))
         (loop for other in (remove line lines)
               never (loop for chunk in other
                             thereis (< top (input-chunk-middle chunk) bottom))))))

(defproperty input.cursor.stays-on-its-line
    ((lines (list (list (frequency (4 (tuple :text (gen-integer-in 1 12)))
                                   (1 (tuple :small (gen-integer-in 1 4)))
                                   (1 (tuple :large (gen-integer-in 1 4)))
                                   (1 (tuple :box (gen-integer-in 1 60))))
                        :max-length 4)
                  :max-length 5))
     (position (gen-integer-in 0 60))
     (spacing (gen-integer-in 0 3)))
    (:suite :mcclim.properties.input :cost :heavy)
  (with-raster-image (pane :width 120 :height 100)
    (setf (stream-vertical-spacing pane) spacing)
    (block editing
      (with-input-editing (pane)
        (setf (climi::%stream-rescanning-p pane) nil
              (input-editor-buffer pane) (coerce (input-line-items lines) 'vector)
              (stream-insertion-pointer pane) (min position (climi::stream-fill-pointer pane)))
        (redraw-input-buffer pane)
        (let* ((point (stream-insertion-pointer pane))
               (seen (input-visual-lines (climi::%stream-prompt-record pane)))
               (own (remove-if-not (lambda (line)
                                     (some (lambda (chunk)
                                             (<= (input-chunk-start chunk) point
                                                 (input-chunk-end chunk)))
                                           line))
                                   seen))
               (cursor (climi::editing-cursor pane))
               (top (nth-value 1 (cursor-position cursor)))
               (bottom (+ top (climi::cursor-height cursor)))
               (style (medium-text-style pane))
               (text-height (+ (text-style-ascent style pane) (text-style-descent style pane))))
          (when (< (length lines) (length seen))
            (classify :wrapped))
          (classify (cond ((null own) :empty-line) ((rest seen) :several-lines) (t :one-line)))
          (holds (some (lambda (line)
                         (input-cursor-fits-p line seen top bottom text-height))
                       (or own '(nil)))
                 "the cursor is from ~,2F to ~,2F at ~D, the lines are ~S"
                 top bottom point seen))
        (return-from editing)))))

;;; Each command of the pointer goes to the thing that the pointer is on, whatever the line holds.

(define-generator gen-input-pieces () #'listp
  (list (frequency (4 (tuple :text (gen-integer-in 1 6)))
                   (2 (tuple :small (gen-integer-in 1 4)))
                   (1 (tuple :box (gen-integer-in 1 20))))
        :max-length 4))

(defproperty input.editor.pointer-commands-find-the-same-place
    ((lines (list (gen-input-pieces) :min-length 1 :max-length 3))
     (x (gen-integer-in 0 119)) (y (gen-integer-in 0 60)))
    (:suite :mcclim.properties.input :cost :heavy)
  (with-raster-image (pane :width 120 :height 100)
    (block editing
      (with-input-editing (pane)
        (let ((cursor (climi::edit-cursor pane))
              (buffer (climi::editor-buffer pane))
              (event (make-instance 'pointer-button-press-event
                                    :sheet pane :pointer nil :x x :y y :modifier-state 0
                                    :button +pointer-middle-button+)))
          (flet ((place-after (function)
                   (setf (climi::%stream-rescanning-p pane) nil
                         (input-editor-buffer pane) (coerce (input-line-items lines) 'vector)
                         (stream-insertion-pointer pane) 0)
                   (redraw-input-buffer pane)
                   (funcall function)
                   (climi::cursor-linear-position cursor)))
            (let ((wanted (place-after
                           (lambda () (climi::update-cursor-position cursor pane event)))))
              (classify (if (zerop wanted) :start :inside))
              (dolist (command '(climi::ie-select-object climi::ie-select-region
                                 climi::ie-request-primary))
                (holds (= wanted (place-after
                                  (lambda ()
                                    (input-call-with-selection
                                     nil (lambda () (funcall command pane buffer event 1))))))
                       "~A" command)))))
        (return-from editing)))))
