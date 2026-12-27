(cl:in-package #:clim-properties)

;;; A buffer keeps its lines in a tree, and a linear position counts the characters and the
;;; newlines before it. A string is the model.

(define-input-descriptor :put (place character)
  (and (typep place '(integer 0)) (characterp character)))
(define-input-descriptor :cut (place) (typep place '(integer 0)))
(define-input-descriptor :rub (place) (typep place '(integer 0)))

(define-generator gen-position-edit ()
    (lambda (value) (descriptor-kind-p value :put :cut :rub))
  (frequency
   (5 (tuple :put (gen-integer-in 0 60) (gen-member #\a #\b #\Newline #\Newline)))
   (1 (tuple :cut (gen-integer-in 0 60)))
   (1 (tuple :rub (gen-integer-in 0 60)))))

(defun position-in-lines (text position)
  "The line and the column of POSITION in TEXT."
  (list (count #\Newline text :end position)
        (- position (input-line-start text position))))

(defun cursor-in-lines (cursor)
  (list (cluffer:line-number cursor) (cluffer:cursor-position cursor)))

(defproperty input.buffer.linear-positions-match-a-string
    ((edits (list (gen-position-edit))) (outside (gen-integer-in 1 9)))
    (:suite :mcclim.properties.input)
  (let* ((buffer (climi::make-internal-buffer))
         (cursor (climi::internal-buffer-cursor buffer))
         (text ""))
    (loop for (kind place character) in edits
          for position = (mod place (1+ (length text)))
          do (setf (climi::cursor-linear-position cursor) position)
             (ecase kind
               (:put
                (climi::smooth-insert-item cursor character)
                (setf text (concatenate 'string (subseq text 0 position) (string character)
                                        (subseq text position))))
               (:cut
                (when (< position (length text))
                  (climi::smooth-delete-item cursor)
                  (setf text (concatenate 'string (subseq text 0 position)
                                          (subseq text (1+ position))))))
               (:rub
                (when (plusp position)
                  (climi::smooth-erase-item cursor)
                  (setf text (concatenate 'string (subseq text 0 (1- position))
                                          (subseq text position)))))))
    (when (find #\Newline text) (classify :several-lines))
    (loop for position to (length text)
          do (setf (climi::cursor-linear-position cursor) position)
             (holds (equal (cursor-in-lines cursor) (position-in-lines text position)))
             (holds (= (climi::cursor-linear-position cursor) position)))
    (dolist (nowhere (list (+ (length text) outside) (- outside)))
      (setf (climi::cursor-linear-position cursor) nowhere)
      (holds (= (climi::cursor-linear-position cursor) (length text))))))

;;; A rescan takes the noise strings behind the scan pointer out of the buffer

(define-generator gen-noisy-items ()
    (lambda (value) (every (lambda (item) (member item '(#\a #\Newline :noise))) value))
  (list (gen-member #\a #\a #\Newline :noise)))

(defun noisy-buffer-contents (editor)
  (map 'list (lambda (item) (if (climi::noise-record-p item) :noise item))
       (climi::buffer-items (climi::editor-buffer editor))))

(defun put-noisy-items (editor items way)
  (let ((items (map 'vector (lambda (item) (if (eq item :noise) (make-noise-string) item))
                    items)))
    (ecase way
      (:set-buffer (setf (input-editor-buffer editor) items))
      (:replace-input (replace-input editor items :buffer-start 0))
      (:one-by-one
       (setf (stream-insertion-pointer editor) 0)
       (loop with cursor = (climi::edit-cursor editor)
             for item across items
             do (climi::smooth-insert-item cursor item))))))

(defproperty input.editor.a-rescan-removes-the-noise-strings-behind-it
    ((items (gen-noisy-items)) (place (gen-integer-in 0 60))
     (way (gen-member :set-buffer :replace-input :one-by-one)))
    (:suite :mcclim.properties.input :cost :stateful)
  (when (find :noise items) (classify :noise))
  (input-call-with-editor
   (lambda (editor)
     (setf (climi::%stream-rescanning-p editor) nil)
     (put-noisy-items editor items way)
     (holds (equal (noisy-buffer-contents editor) items))
     (let ((pointer (mod place (1+ (length items)))))
       (reset-scan-pointer editor pointer)
       (holds (= (stream-scan-pointer editor) pointer))
       (holds (equal (noisy-buffer-contents editor)
                     (remove :noise items :start pointer))))
     (reset-scan-pointer editor 0)
     (holds (= (stream-scan-pointer editor) 0))
     (holds (equal (noisy-buffer-contents editor) (remove :noise items))))))

;;; Order of cursors

(defproperty input.buffer.cursors-compare-like-their-positions
    ((text (gen-input-lines)) (length (gen-integer-in 0 60))
     (places (list (tuple (gen-integer-in 0 200) (gen-integer-in 0 200)))))
    (:suite :mcclim.properties.input)
  (let* ((buffer (climi::make-internal-buffer))
         (cursor (climi::internal-buffer-cursor buffer))
         (other (climi::make-buffer-cursor :lsticky))
         (text (concatenate 'string text (make-string length :initial-element #\Newline))))
    (climi::smooth-insert-input cursor text)
    (climi::attach-mark other cursor)
    (loop for (place other-place) in places
          for position = (mod place (1+ (length text)))
          for other-position = (mod other-place (1+ (length text)))
          for line = (first (position-in-lines text position))
          for other-line = (first (position-in-lines text other-position))
          do (setf (climi::cursor-linear-position cursor) position
                   (climi::cursor-linear-position other) other-position)
             (unless (= line other-line) (classify :other-line))
             (holds (= (climi::cursor-compare cursor other)
                       (signum (- position other-position))))
             (holds (= (climi::cursor-compare cursor (cluffer:line other))
                       (signum (- line other-line)))))))

;;; A key draws the lines that it changes and keeps the others

(defun input-lines-drawn (editor function)
  "How many lines the EDITOR draws while FUNCTION runs and the input is shown again."
  (let ((count 0))
    (redraw-input-buffer editor)
    (sb-int:encapsulate 'climi::replay-input-line 'input-lines-drawn
                        (lambda (function &rest arguments)
                          (incf count)
                          (apply function arguments)))
    (unwind-protect (progn (funcall function)
                           (redraw-input-buffer editor))
      (sb-int:unencapsulate 'climi::replay-input-line 'input-lines-drawn))
    count))

(defproperty input.editor.a-key-draws-the-lines-that-it-changes
    ((others (gen-integer-in 0 20)) (place (gen-integer-in 0 60))
     (key (gen-member :character :motion :nothing)))
    (:suite :mcclim.properties.input :cost :heavy)
  (with-raster-image (pane :width 120 :height 100)
    (block editing
      (with-input-editing (pane)
        (setf (climi::%stream-rescanning-p pane) nil
              (input-editor-buffer pane)
              (coerce (format nil "ab~{~%~A~}" (make-list others :initial-element "cd")) 'vector)
              (stream-insertion-pointer pane)
              (mod place (1+ (climi::stream-fill-pointer pane))))
        (holds (= (1+ others) (cluffer:line-count (climi::editor-buffer pane))))
        (classify key)
        (let ((drawn (input-lines-drawn
                      pane
                      (lambda ()
                        (ecase key
                          (:character (input-send-text pane "x"))
                          (:motion (input-send-command pane :backward))
                          (:nothing))))))
          (holds (= drawn (if (eq key :character) 1 0)) "~D lines are drawn" drawn))
        (return-from editing)))))
