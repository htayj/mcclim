(cl:in-package #:clim-properties)

(defmacro define-input-descriptor (kind lambda-list valid)
  "Define a descriptor that a property reads as data."
  `(define-descriptor ,kind ,lambda-list
     :valid ,valid
     :realize (list ,kind ,@lambda-list)))

(defstruct (input-model (:constructor make-input-model (&optional (text "") (point 0))))
  (text "" :type string)
  (point 0 :type (integer 0))
  (ring '() :type list)
  (killing nil))

(defun input-model-end (model)
  (length (input-model-text model)))

(defun input-model-splice (model start end replacement)
  "Replace the text from START to END and leave the point after REPLACEMENT."
  (let ((text (input-model-text model)))
    (setf (input-model-text model)
          (concatenate 'string (subseq text 0 start) replacement (subseq text end))
          (input-model-point model) (+ start (length replacement)))
    (subseq text start end)))

(defun input-line-start (text position)
  (let ((newline (position #\Newline text :end position :from-end t)))
    (if newline (1+ newline) 0)))

(defun input-line-end (text position)
  (or (position #\Newline text :start position) (length text)))

(defun input-model-move-lines (model offset)
  "Move to the same column OFFSET lines away, staying inside the text."
  (let* ((text (input-model-text model))
         (start (input-line-start text (input-model-point model)))
         (column (- (input-model-point model) start)))
    (loop repeat (abs offset)
          do (setf start (if (minusp offset)
                             (input-line-start text (max 0 (1- start)))
                             (let ((end (input-line-end text start)))
                               (if (= end (length text)) start (1+ end))))))
    (setf (input-model-point model)
          (min (+ start column) (input-line-end text start)))))

(defun input-word-end (text position)
  "At least one character on, then up to a space or the end of the line."
  (if (= position (length text))
      position
      (or (position-if (lambda (character) (find character '(#\Space #\Newline)))
                       text :start (1+ position))
          (length text))))

(defun input-word-start (text position)
  (if (zerop position)
      0
      (let ((before (position-if (lambda (character) (find character '(#\Space #\Newline)))
                                 text :end (1- position) :from-end t)))
        (if before (1+ before) 0))))

(defun input-kill-line-end (text position)
  (let ((end (input-line-end text position)))
    (if (= end position)
        (min (length text) (1+ position))
        end)))

(defun input-model-delete (model)
  (let ((point (input-model-point model)))
    (when (< point (input-model-end model))
      (input-model-splice model point (1+ point) ""))))

(defun input-model-erase (model)
  (let ((point (input-model-point model)))
    (when (plusp point)
      (input-model-splice model (1- point) point ""))))

(defun input-model-move (model destination)
  (let ((text (input-model-text model))
        (point (input-model-point model)))
    (setf (input-model-point model)
          (ecase destination
            (:forward (min (length text) (1+ point)))
            (:backward (max 0 (1- point)))
            (:forward-word (input-word-end text point))
            (:backward-word (input-word-start text point))
            (:bol (input-line-start text point))
            (:eol (input-line-end text point))
            (:bob 0)
            (:eob (length text))))))

(defun input-model-save (model killed in-front)
  (cond ((string= killed ""))
        ((not (and (input-model-killing model) (input-model-ring model)))
         (push killed (input-model-ring model)))
        (in-front
         (setf (first (input-model-ring model))
               (concatenate 'string killed (first (input-model-ring model)))))
        (t
         (setf (first (input-model-ring model))
               (concatenate 'string (first (input-model-ring model)) killed)))))

(defun input-model-kill (model command)
  "Kill as COMMAND does. Consecutive kills make one entry of the kill ring."
  (let* ((text (input-model-text model))
         (point (input-model-point model))
         (killed (ecase command
                   (:kill-line
                    (input-model-splice model point (input-kill-line-end text point) ""))
                   (:delete-word
                    (input-model-splice model point (input-word-end text point) ""))
                   (:erase-word
                    (input-model-splice model (input-word-start text point) point "")))))
    (input-model-save model killed (eq command :erase-word))
    killed))

(defun input-model-delete-objects (model command count)
  "Delete COUNT characters, which is more than one, into the kill ring."
  (let* ((point (input-model-point model))
         (other (if (eq command :erase)
                    (max 0 (- point count))
                    (min (input-model-end model) (+ point count))))
         (killed (input-model-splice model (min point other) (max point other) "")))
    (input-model-save model killed (eq command :erase))
    (setf (input-model-killing model) nil)))

(defun input-model-insert (model string)
  (let ((point (input-model-point model)))
    (input-model-splice model point point string)))

(defun input-model-command (model command)
  (let ((kill (member command '(:kill-line :delete-word :erase-word))))
    (ecase command
      ((:forward :backward :forward-word :backward-word :bol :eol :bob :eob)
       (input-model-move model command))
      (:next-line (input-model-move-lines model 1))
      (:previous-line (input-model-move-lines model -1))
      (:delete (input-model-delete model))
      (:erase (input-model-erase model))
      ((:kill-line :delete-word :erase-word) (input-model-kill model command))
      (:newline (input-model-insert model (string #\Newline)))
      (:open-line
       (let ((point (input-model-point model)))
         (input-model-insert model (string #\Newline))
         (setf (input-model-point model) point)))
      (:clear (input-model-splice model 0 (input-model-end model) ""))
      (:yank (input-model-insert model (or (first (input-model-ring model)) ""))))
    (setf (input-model-killing model) (and kill t))))

;;; Operations on the internal buffer itself

(defparameter *input-characters* (coerce '(#\a #\b #\Space #\Newline) 'string))

(defun input-text-p (value)
  (and (stringp value)
       (every (lambda (character) (find character *input-characters*)) value)))

(define-generator gen-input-text () #'input-text-p
  (gen-string-of *input-characters*))

(define-input-descriptor :insert (character)
  (find character *input-characters*))
(define-input-descriptor :insert-string (string)
  (input-text-p string))
(define-input-descriptor :set-position (position)
  (typep position '(integer 0)))
(define-input-descriptor :buffer-command (command)
  (member command '(:forward :backward :delete :erase :bol :eol :bob :eob
                           :next-line :previous-line :kill-line)))

(define-generator gen-input-buffer-operation ()
    (lambda (value)
      (descriptor-kind-p value :insert :insert-string :set-position :buffer-command))
  (frequency
   (4 (tuple :insert (gen-member #\a #\b #\Space #\Newline)))
   (1 (tuple :insert-string (gen-input-text)))
   (2 (tuple :set-position (gen-natural)))
   (8 (tuple :buffer-command
             (gen-member :forward :backward :delete :erase :bol :eol :bob :eob
                         :next-line :previous-line :kill-line)))))

(defun input-buffer-command (buffer cursor command)
  (ecase command
    (:forward (climi::smooth-forward-item cursor))
    (:backward (climi::smooth-backward-item cursor))
    (:delete (climi::smooth-delete-item cursor))
    (:erase (climi::smooth-erase-item cursor))
    (:bol (cluffer:beginning-of-line cursor))
    (:eol (cluffer:end-of-line cursor))
    (:bob (climi::smooth-beg-of-buffer buffer cursor))
    (:eob (climi::smooth-end-of-buffer buffer cursor))
    (:next-line (climi::smooth-move-line buffer cursor 1))
    (:previous-line (climi::smooth-move-line buffer cursor -1))
    (:kill-line (climi::smooth-kill-line cursor))))

(defun input-command-result (command text point)
  "The character that COMMAND passes over or removes, or NIL at an end."
  (ecase command
    ((:forward :delete) (when (< point (length text)) (char text point)))
    ((:backward :erase) (when (plusp point) (char text (1- point))))))

(defun input-check-buffer (buffer cursor model)
  (holds (string= (climi::internal-buffer-string buffer) (input-model-text model)))
  (holds (= (climi::cursor-linear-position cursor) (input-model-point model))))

(defun input-make-buffer (text)
  "A buffer that holds TEXT, and its cursor at the start."
  (let* ((buffer (climi::make-internal-buffer))
         (cursor (climi::internal-buffer-cursor buffer)))
    (climi::smooth-insert-input cursor text)
    (climi::smooth-beg-of-buffer buffer cursor)
    (values buffer cursor)))

(defun input-apply-buffer-operation (buffer cursor model operation)
  (destructuring-bind (kind argument) operation
    (ecase kind
      (:insert
       (climi::smooth-insert-item cursor argument)
       (input-model-insert model (string argument)))
      (:insert-string
       (climi::smooth-insert-input cursor argument)
       (input-model-insert model argument))
      (:set-position
       (let ((position (mod argument (1+ (input-model-end model)))))
         (setf (climi::cursor-linear-position cursor) position
               (input-model-point model) position)))
      (:buffer-command
       (let ((text (input-model-text model))
             (point (input-model-point model)))
         (case argument
           ((:forward :backward :delete :erase)
            (holds (eql (input-buffer-command buffer cursor argument)
                        (input-command-result argument text point))))
           (:kill-line
            (if (= point (length text))
                (holds (typep (nth-value 1 (ignore-errors
                                            (climi::smooth-kill-line cursor)))
                              'cluffer:end-of-buffer))
                (holds (equal (coerce (climi::smooth-kill-line cursor) 'list)
                              (coerce (subseq text point (input-kill-line-end text point))
                                      'list)))))
           (t (input-buffer-command buffer cursor argument)))
         (input-model-command model argument))))))

(defproperty input.buffer.matches-model
    ((operations (list (gen-input-buffer-operation))))
    (:suite :mcclim.properties.input :cost :stateful)
  (multiple-value-bind (buffer cursor) (input-make-buffer "")
    (let ((model (make-input-model)))
      (dolist (operation operations)
        (input-apply-buffer-operation buffer cursor model operation)
        (input-check-buffer buffer cursor model))
      (classify (if (find #\Newline (input-model-text model)) :several-lines :one-line)))))

(defproperty input.buffer.position-reads-back
    ((text (gen-input-text)))
    (:suite :mcclim.properties.input)
  (multiple-value-bind (buffer cursor) (input-make-buffer text)
    (loop for position from 0 to (length text)
          do (setf (climi::cursor-linear-position cursor) position)
             (holds (= (climi::cursor-linear-position cursor) position))
             (climi::smooth-insert-item cursor #\b)
             (holds (string= (climi::internal-buffer-string buffer)
                             (concatenate 'string (subseq text 0 position) "b"
                                          (subseq text position))))
             (climi::smooth-erase-item cursor))))

(defproperty input.buffer.kill-then-insert-restores
    ((text (gen-input-text)) (position (gen-natural)))
    (:suite :mcclim.properties.input)
  (multiple-value-bind (buffer cursor) (input-make-buffer text)
    (let ((position (mod position (1+ (length text)))))
      (when (= position (length text))
        (discard))
      (classify (if (char= (char text position) #\Newline) :newline :rest-of-line))
      (setf (climi::cursor-linear-position cursor) position)
      (climi::smooth-insert-input cursor (climi::smooth-kill-line cursor))
      (holds (string= (climi::internal-buffer-string buffer) text)))))

(defun input-track-mark (position point operation sticky-right)
  "Where a mark at POSITION goes when OPERATION edits the text at POINT."
  (ecase operation
    (:insertion (if (or (> position point) (and sticky-right (= position point)))
                    (1+ position)
                    position))
    (:deletion (if (> position point) (1- position) position))))

(defproperty input.buffer.marks-track-edits
    ((text (gen-input-text)) (left (gen-natural)) (right (gen-natural))
     (operations (list (gen-input-buffer-operation))))
    (:suite :mcclim.properties.input :cost :stateful)
  (multiple-value-bind (buffer cursor) (input-make-buffer text)
    (let* ((model (make-input-model text))
           (places (list (mod left (1+ (length text))) (mod right (1+ (length text)))))
           (marks (list (climi::make-buffer-cursor :lsticky)
                        (climi::make-buffer-cursor :rsticky))))
      (mapc (lambda (mark place)
              (climi::attach-mark mark (cluffer:find-line buffer 0))
              (climi::attach-mark mark place))
            marks places)
      (dolist (operation operations)
        (let ((before (length (input-model-text model)))
              (point (input-model-point model)))
          (input-apply-buffer-operation buffer cursor model operation)
          (let* ((growth (- (length (input-model-text model)) before))
                 (kind (if (plusp growth) :insertion :deletion))
                 (point (if (equal operation '(:buffer-command :erase))
                            (max 0 (1- point))
                            point)))
            (loop for index from 0 below (abs growth)
                  for at = (if (plusp growth) (+ point index) point)
                  do (setf places (list (input-track-mark (first places) at kind nil)
                                        (input-track-mark (second places) at kind t)))))
          (holds (equal (mapcar #'climi::cursor-linear-position marks) places)))))))

;;; Slides

(defproperty input.slides.extend-and-edit
    ((text (gen-input-text)) (anchor (gen-natural))
     (extensions (list (gen-natural)))
     (replacement (gen-input-text)))
    (:suite :mcclim.properties.input)
  (multiple-value-bind (buffer cursor) (input-make-buffer text)
    (let* ((slide (climi::make-buffer-slide (cluffer:find-line buffer 0)))
           (limit (1+ (length text)))
           (anchor (mod anchor limit))
           (start anchor)
           (end anchor))
      (climi::attach-mark slide anchor)
      (dolist (extension extensions)
        (let ((position (mod extension limit)))
          (setf (climi::cursor-linear-position cursor) position
                start (min anchor position)
                end (max anchor position))
          (climi::extend-buffer-slide slide cursor)
          (holds (climi::cursor<= (climi::lcursor slide) (climi::rcursor slide)))
          (holds (= (climi::cursor-linear-position (climi::lcursor slide)) start))
          (holds (= (climi::cursor-linear-position (climi::rcursor slide)) end))))
      (classify (if (= start end) :empty :extended))
      (holds (string= (climi::slide-string slide) (subseq text start end)))
      (climi::smooth-delete-input slide)
      (holds (string= (climi::internal-buffer-string buffer)
                      (concatenate 'string (subseq text 0 start) (subseq text end))))
      (climi::smooth-replace-input slide replacement)
      (holds (string= (climi::slide-string slide) replacement))
      (holds (string= (climi::internal-buffer-string buffer)
                      (concatenate 'string (subseq text 0 start) replacement
                                   (subseq text end)))))))
