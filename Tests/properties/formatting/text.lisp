(cl:in-package #:clim-properties)

;;; Capturing output with real font metrics

(defparameter *formatting-page-width* 1000)

(defun formatting-call-with-stream (function)
  "Call FUNCTION with a recording stream whose cursor is at 0,0 and whose text
margin is *FORMATTING-PAGE-WIDTH*. Return the record of its output, then its
values."
  (let ((record nil) (values '()))
    (with-output-to-drawing-stream (stream :raster :pattern
                                           :width *formatting-page-width* :height 16)
      (setf record (with-output-to-output-record (stream)
                     (setf values (multiple-value-list (funcall function stream))))))
    (values-list (cons record values))))

(defmacro formatting-capture ((stream) &body body)
  `(formatting-call-with-stream (lambda (,stream) ,@body)))

(defun formatting-close-p (a b &optional (tolerance 1/1000))
  (<= (abs (- a b)) tolerance))

(defun formatting-edges (record)
  (multiple-value-list (bounding-rectangle* record)))

(defun formatting-left (record) (bounding-rectangle-min-x record))
(defun formatting-top (record) (bounding-rectangle-min-y record))
(defun formatting-right (record) (bounding-rectangle-max-x record))
(defun formatting-bottom (record) (bounding-rectangle-max-y record))

(defun formatting-round (number) (round number 1/1000))

(defun formatting-recorded-height (stream)
  "The height of a word when it is recorded."
  (bounding-rectangle-height
   (with-output-to-output-record (stream)
     (write-string "a" stream))))

(defun formatting-find-records (predicate record &key inside-matches)
  "The descendants of RECORD that satisfy PREDICATE, in order of output. Do not
look inside a match unless INSIDE-MATCHES."
  (let ((found '()))
    (labels ((visit (record)
               (let ((match (funcall predicate record)))
                 (when match
                   (push record found))
                 (when (or (not match) inside-matches)
                   (descend record))))
             (descend (record)
               (map-over-output-records #'visit record)))
      (descend record))
    (nreverse found)))

(defun formatting-text-record-p (record)
  (typep record 'climi::draw-text-output-record))

(defun formatting-text-string (record)
  (coerce (slot-value record 'climi::string) 'simple-string))

(defun formatting-lines (record)
  "The non-empty text lines of RECORD from top to bottom, as (STRING LEFT RIGHT)."
  (let ((lines (make-hash-table :test 'eql)))
    (dolist (text (formatting-find-records #'formatting-text-record-p record))
      (unless (string= (formatting-text-string text) "")
        (push text (gethash (round (formatting-top text)) lines))))
    (loop for top in (sort (alexandria:hash-table-keys lines) #'<)
          for texts = (sort (reverse (gethash top lines)) #'< :key #'formatting-left)
          collect (list (apply #'concatenate 'string
                               (mapcar #'formatting-text-string texts))
                        (formatting-left (first texts))
                        (reduce #'max texts :key #'formatting-right)))))

;;; Words

(defun formatting-word-p (value)
  (and (stringp value) (plusp (length value)) (not (find #\space value))))

(defun formatting-words-p (value)
  (and (consp value) (eq (first value) :words) (rest value)
       (every #'formatting-word-p (rest value))))

(defun gen-formatting-word (&optional (characters "abcdeg"))
  "Words of 1 to 6 characters, which stay below 60 pixels in the default style."
  (generator (map (lambda (first others) (concatenate 'string (string first) others))
                  (apply #'gen-member (coerce characters 'list))
                  (gen-string-of characters :max-length 5))))

(define-generator gen-formatting-words (&key (characters "abcdeg")) #'formatting-words-p
  (map (lambda (first others) (list* :words first others))
       (gen-formatting-word characters)
       (list (gen-formatting-word characters))))

(defun formatting-join (words &optional (separator " "))
  (format nil "~{~A~}" (loop for (word . more) on words
                             collect word
                             when more collect separator)))

(defun formatting-split (string separator)
  (remove "" (uiop:split-string string :separator (list separator)) :test #'string=))

;;; Line breaking

(defun formatting-character-width (character)
  "A model font in which a newline has no width."
  (case character
    (#\newline 0)
    ((#\m #\w) 3)
    ((#\i #\space) 1)
    (t 2)))

(defun formatting-string-width (string start end)
  (loop for index from start below end
        sum (formatting-character-width (char string index))))

(defun formatting-line-breaks (string &rest options)
  (apply #'climi::line-breaks string #'formatting-string-width options))

(defun formatting-opportunity-p (character strategy)
  (ecase strategy
    (:words (find character '(#\space #\newline)))
    (:characters t)
    (:dashes (eql character #\-))))

(defun formatting-strategy (strategy)
  (ecase strategy
    (:words t)
    (:characters nil)
    (:dashes '(#\-))))

(defproperty formatting.line-breaks.pieces-fit
    ((string (gen-string-of "ami -w" :max-length 40))
     (margin (gen-integer-in 1 24)) (offset (gen-integer-in -10 24))
     (strategy (gen-member :words :characters :dashes)))
    (:suite :mcclim.properties.formatting :cost :stateful)
  (let* ((breaks (formatting-line-breaks string :margin margin :initial-offset offset
                                                :break-strategy (formatting-strategy strategy)))
         (end (length string)))
    (if (zerop end)
        (holds (null breaks))
        (progn
          (holds (= end (alexandria:lastcar breaks)))
          (holds (apply #'< (if (eql 0 (first breaks)) -1 0) breaks))
          (loop for start = 0 then break
                for line-offset = offset then 0
                for break in breaks
                for width = (formatting-string-width string start break)
                for opportunity = (and (< start break)
                                       (formatting-opportunity-p
                                        (char string (1- break)) strategy))
                do (holds (or (<= (+ line-offset width) margin)
                              (<= (- break start) 1))
                          "the piece from ~D to ~D is too wide" start break)
                   (when (and (< break end) (not opportunity) (< start break))
                     (classify :emergency)
                     (holds (notany (lambda (character)
                                      (formatting-opportunity-p character strategy))
                                    (subseq string start break))
                            "the break at ~D ignores an earlier opportunity" break))
                   (when (and (< start break end) opportunity)
                     (classify :at-an-opportunity)
                     (let ((next (position-if (lambda (character)
                                                (formatting-opportunity-p character strategy))
                                              string :start break)))
                       (holds (> (+ line-offset
                                    (formatting-string-width string start
                                                             (if next (1+ next) end)))
                                 margin)
                              "more fits before the break at ~D" break))))))))

(defproperty formatting.line-breaks.newlines-always-break
    ((string (gen-string-of '(#\a #\space #\newline) :max-length 40))
     (margin (gen-integer-in 2 24)) (words (gen-boolean)))
    (:suite :mcclim.properties.formatting :cost :stateful)
  (let ((breaks (formatting-line-breaks string :margin margin :break-strategy words)))
    (loop for index from 0 below (length string)
          when (char= #\newline (char string index))
            do (holds (member (1+ index) breaks) "after the newline at ~D" index))))

(defproperty formatting.line-breaks.no-margin-breaks-at-newlines
    ((string (gen-string-of '(#\a #\space #\newline))) (words (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (holds (equal (loop for index from 0 below (length string)
                      when (char= #\newline (char string index))
                        collect (1+ index))
                (formatting-line-breaks string :margin nil :break-strategy words))))

(defproperty formatting.line-breaks.always-ends
    ((string (gen-string-of '(#\a #\m #\space #\- #\newline)))
     (width (gen-member 0 1 3 :font)) (margin (gen-member nil -4 0 1 2 5 20))
     (offset (gen-integer-in -10 24)) (strategy (gen-member :words :characters :dashes))
     (count (gen-member nil 1 3)))
    (:suite :mcclim.properties.formatting :cost :stateful)
  (classify (cond ((null margin) :no-margin) ((plusp margin) :margin) (t :no-room)))
  (let* ((end (length string))
         (width (if (eq width :font) #'formatting-string-width width))
         (steps 0)
         (limit (* 4 (expt (+ end 2) 2)))
         (break-fn (climi::make-break-function (formatting-strategy strategy)))
         (breaks (climi::line-breaks
                  string width
                  :margin margin :initial-offset offset :count count
                  :break-strategy (lambda (string start index)
                                    (when (> (incf steps) limit)
                                      (error "LINE-BREAKS does not end."))
                                    (funcall break-fn string start index)))))
    (holds (apply #'< -1 (append breaks (list (1+ end)))) "the breaks are ~S" breaks)
    (when count
      (holds (<= (length breaks) (1+ count))))
    (when (and margin (null count) (plusp end))
      (holds (eql end (alexandria:lastcar breaks))))))

(defproperty formatting.line-breaks.bounds-and-count
    ((prefix (gen-string-of "am ")) (string (gen-string-of "am " :max-length 40))
     (suffix (gen-string-of "am ")) (margin (gen-integer-in 3 24))
     (count (gen-integer-in 0 6)))
    (:suite :mcclim.properties.formatting :cost :stateful)
  (let* ((whole (concatenate 'string prefix string suffix))
         (start (length prefix))
         (end (+ start (length string)))
         (breaks (formatting-line-breaks string :margin margin)))
    (holds (equal (mapcar (lambda (break) (+ start break)) breaks)
                  (formatting-line-breaks whole :margin margin :start start :end end)))
    (holds (equal (subseq breaks 0 (min count (length breaks)))
                  (formatting-line-breaks string :margin margin :count count)))))

;;; Filling. Every body that is not about flushing ends with FINISH-OUTPUT.

(defun formatting-fill (string width &rest options)
  (formatting-lines
   (formatting-capture (stream)
     (flet ((write-it (stream)
              (write-string string stream)
              (finish-output stream)))
       (destructuring-bind (&key (break-characters '(#\space)) prefix initially) options
         (filling-output (stream :fill-width width :break-characters break-characters
                                 :after-line-break prefix
                                 :after-line-break-initially initially)
           (write-it stream)))))))

(defun formatting-text-width (string)
  (nth-value 1 (formatting-capture (stream)
                 (values (stream-string-width stream string)))))

(defparameter *formatting-bearing* 2
  "Glyphs may extend this far beyond the cursor positions around them.")

(defproperty formatting.filling.breaks-between-words
    ((words (gen-formatting-words)) (width (gen-integer-in 80 200)))
    (:suite :mcclim.properties.formatting)
  (let* ((words (rest words))
         (lines (formatting-fill (formatting-join words) width))
         (contents (loop for (string) in lines collect (formatting-split string #\space))))
    (classify (if (rest lines) :broken :one-line))
    (holds (equal words (apply #'append contents)) "the lines are ~S" lines)
    (loop for (string nil right) in lines
          do (holds (<= right (+ width *formatting-bearing*)) "the line ~S" string))
    (loop for (line next) on contents
          while next
          do (let ((longer (formatting-join (append line (list (first next) "")))))
               (holds (> (+ (formatting-text-width longer) *formatting-bearing*) width)
                      "~S fits on one line" longer)))))

(defproperty formatting.filling.keeps-other-scripts
    ((words (gen-formatting-words
             :characters (list #\a #\1 (code-char #x5D0) (code-char #x5D1) (code-char #x628)
                               (code-char #x301) (code-char #x4E00))))
     (width (gen-integer-in 120 200)))
    (:suite :mcclim.properties.formatting)
  (let* ((words (rest words))
         (lines (formatting-fill (formatting-join words) width)))
    (holds (equal words (loop for (string) in lines
                              append (formatting-split string #\space)))
           "the lines are ~S" lines)
    (loop for (string nil right) in lines
          do (holds (<= right (+ width *formatting-bearing*)) "the line ~S" string))))

(defproperty formatting.filling.prefix-starts-lines
    ((words (gen-formatting-words)) (width (gen-integer-in 90 200))
     (prefix (gen-member "> " "--" ">>> ")) (initially (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let* ((words (rest words))
         (lines (formatting-fill (formatting-join words) width
                                 :prefix prefix :initially initially)))
    (classify (if (rest lines) :broken :one-line))
    (loop for (string nil right) in lines
          for first = t then nil
          for prefixed = (or initially (not first))
          do (holds (<= right (+ width *formatting-bearing*)) "the line ~S" string)
             (holds (eq prefixed (uiop:string-prefix-p prefix string)))
          append (formatting-split (subseq string (if prefixed (length prefix) 0)) #\space)
            into contents
          finally (holds (equal words contents)))))

(defproperty formatting.filling.prefix-follows-newlines
    ((before (gen-formatting-word)) (after (gen-formatting-word)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (let ((lines (formatting-fill (format nil "~A~%~A" before after) 200 :prefix "> ")))
    (holds (equal (list before (concatenate 'string "> " after))
                  (mapcar #'first lines)))))

(defproperty formatting.filling.obeys-break-characters
    ((words (gen-formatting-words)) (width (gen-integer-in 80 200)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let* ((words (rest words))
         (lines (formatting-fill (formatting-join words "-") width
                                 :break-characters '(#\-))))
    (holds (equal words (loop for (string) in lines
                              append (formatting-split string #\-)))
           "the lines are ~S" lines)))

(defproperty formatting.filling.keeps-long-words-whole
    ((length (gen-integer-in 1 40)))
    (:suite :mcclim.properties.formatting)
  (let ((word (make-string length :initial-element #\a)))
    (holds (equal (list word) (mapcar #'first (formatting-fill word 100))))))

(defproperty formatting.filling.needs-no-flush
    ((words (gen-formatting-words)) (width (gen-integer-in 80 200)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let ((string (formatting-join (rest words))))
    (holds (equal (formatting-fill string width)
                  (formatting-lines
                   (formatting-capture (stream)
                     (filling-output (stream :fill-width width
                                             :break-characters '(#\space))
                       (write-string string stream))))))))

(defproperty formatting.filling.flushing-does-not-split-words
    ((words (gen-formatting-words)) (width (gen-integer-in 80 200)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let* ((words (rest words))
         (lines (formatting-lines
                 (formatting-capture (stream)
                   (filling-output (stream :fill-width width :break-characters '(#\space))
                     (dolist (word words)
                       (write-string word stream)
                       (write-string " " stream)
                       (finish-output stream)))))))
    (holds (equal words (loop for (string) in lines
                              append (formatting-split string #\space)))
           "the lines are ~S" lines)))

(defproperty formatting.filling.default-width-is-80-characters
    ((words (gen-integer-in 1 60)))
    (:suite :mcclim.properties.formatting)
  (let ((string (formatting-join (loop repeat words collect "mmm"))))
    (flet ((fill-by-default (stream)
             (filling-output (stream :break-characters '(#\space))
               (write-string string stream)
               (finish-output stream))))
      (holds (equal (formatting-fill string '(80 :character))
                    (formatting-lines
                     (formatting-capture (stream) (fill-by-default stream))))))))

;;; Indentation

(defun formatting-write-line (stream string)
  (write-string string stream)
  (terpri stream))

(defproperty formatting.indenting.lines-start-at-the-indentation
    ((outer (gen-integer-in 0 60)) (inner (gen-integer-in 0 60))
     (first (gen-formatting-words)) (second (gen-formatting-words))
     (last (gen-formatting-words)))
    (:suite :mcclim.properties.formatting)
  (let ((after '()))
    (flet ((write-words (stream words)
             (dolist (word (rest words))
               (formatting-write-line stream word)))
           (note-position (stream)
             (push (stream-cursor-position stream) after)))
      (let ((lines (formatting-lines
                    (formatting-capture (stream)
                      (indenting-output (stream outer)
                        (write-words stream first)
                        (indenting-output (stream inner)
                          (write-words stream second))
                        (note-position stream)
                        (write-words stream last))
                      (note-position stream)))))
        (holds (equal (list 0 outer) (mapcar #'round after)))
        (holds (equal (append (rest first) (rest second) (rest last))
                      (mapcar #'first lines)))
        (loop for (string left) in lines
              for indentation in (append (mapcar (constantly outer) (rest first))
                                         (mapcar (constantly (+ outer inner)) (rest second))
                                         (mapcar (constantly outer) (rest last)))
              do (holds (<= indentation left (+ indentation *formatting-bearing*))
                        "the line ~S" string))))))

(defproperty formatting.indenting.accepts-every-space-specification
    ((count (gen-integer-in 0 5)) (kind (gen-member :number :string :character)))
    (:suite :mcclim.properties.formatting)
  (multiple-value-bind (record expected)
      (formatting-capture (stream)
        (let ((expected (ecase kind
                          (:number count)
                          (:string (text-size stream (make-string count :initial-element #\a)))
                          (:character (* count (stream-character-width stream #\M))))))
          (indenting-output (stream (ecase kind
                                      (:number count)
                                      (:string (make-string count :initial-element #\a))
                                      (:character (list count :character))))
            (formatting-write-line stream "a"))
          expected))
    (let ((left (second (first (formatting-lines record)))))
      (holds (<= expected left (+ expected *formatting-bearing*))))))

(defproperty formatting.indenting.needs-no-final-newline
    ((indentation (gen-integer-in 0 60)) (words (gen-formatting-words)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (let ((lines (formatting-lines
                (formatting-capture (stream)
                  (indenting-output (stream indentation)
                    (loop for (word . more) on (rest words)
                          do (write-string word stream)
                             (when more (terpri stream))))))))
    (loop for (string left) in lines
          do (holds (<= indentation left (+ indentation *formatting-bearing*))
                    "the line ~S" string))))

(defproperty formatting.indenting.leaves-earlier-output-alone
    ((indentation (gen-integer-in 0 60)) (before (gen-formatting-word)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (let ((lines (formatting-lines
                (formatting-capture (stream)
                  (write-string before stream)
                  (indenting-output (stream indentation)
                    (terpri stream)
                    (formatting-write-line stream "b"))))))
    (holds (string= before (first (first lines))))
    (holds (<= 0 (second (first lines)) *formatting-bearing*))))

;;; Text takes the same room recorded or drawn.

(defun formatting-place-after (function)
  "The cursor after FUNCTION has written on a new stream, then the edges of a letter that follows."
  (let ((places '()))
    (with-output-to-drawing-stream (stream :raster :pattern
                                           :width *formatting-page-width* :height 100)
      (with-output-recording-options (stream :record t :draw t)
        (write-string "x" stream)
        (funcall function stream)
        (stream-close-text-output-record stream)
        (setf places (multiple-value-list (stream-cursor-position stream)))
        (write-string "z" stream)
        (finish-output stream)
        (stream-close-text-output-record stream)
        (dolist (text (formatting-find-records #'formatting-text-record-p
                                               (stream-output-history stream)))
          (when (find #\z (formatting-text-string text))
            (setf places (append places (list (formatting-right text)
                                              (formatting-bottom text))))))))
    places))

(defun formatting-write-sized (stream string size order record draw)
  (ecase order
    (:inside (with-output-recording-options (stream :record record :draw draw)
               (with-text-size (stream size) (write-string string stream))))
    (:outside (with-text-size (stream size)
                (with-output-recording-options (stream :record record :draw draw)
                  (write-string string stream))))))

(defproperty formatting.text.takes-its-room-unrecorded
    ((word (gen-formatting-word)) (size (gen-integer-in 4 48))
     (order (gen-member :inside :outside)))
    (:suite :mcclim.properties.formatting)
  (flet ((places (record draw)
           (formatting-place-after
            (lambda (stream)
              (formatting-write-sized stream word size order record draw)))))
    (let ((expected (places t t)))
      (holds (= 4 (length expected)))
      (loop for (record draw) in '((t nil) (nil t))
            for found = (places record draw)
            do (holds (= (length expected) (length found)))
               (holds (every #'formatting-close-p expected found)
                      "record ~S, draw ~S" record draw)))))

;;; Indentation moves output sideways and leaves the height of every line alone.

(defun formatting-write-item (stream item)
  (ecase (first item)
    (:text (write-string (second item) stream))
    (:newline (terpri stream))
    (:fresh (fresh-line stream))
    (:large (with-text-size (stream 30) (write-string "L" stream)))
    (:table (formatting-table (stream)
              (loop repeat (second item)
                    do (formatting-row (stream)
                         (formatting-cell (stream)
                           (write-string "t" stream))))))))

(defun formatting-items-p (items)
  (every (lambda (item)
           (and (consp item) (member (first item) '(:text :newline :fresh :large :table))))
         items))

(define-generator gen-formatting-items () #'formatting-items-p
  (list (chain ((kind (gen-member :text :newline :fresh :large :table)))
          (ecase kind
            (:text (generator (tuple :text (gen-formatting-word))))
            (:newline (generator (tuple :newline)))
            (:fresh (generator (tuple :fresh)))
            (:large (generator (tuple :large)))
            (:table (generator (tuple :table (gen-integer-in 1 4))))))
        :max-length 4))

(defproperty formatting.indenting.keeps-line-heights
    ((outer (gen-integer-in 0 60)) (inner (gen-member nil 0 16))
     (before (gen-formatting-items)) (inside (gen-formatting-items))
     (after (gen-formatting-items)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (labels ((write-items (stream items)
             (dolist (item items)
               (formatting-write-item stream item)))
           (tops (indented)
             (let ((record
                     (formatting-capture (stream)
                       (write-items stream before)
                       (cond ((not indented) (write-items stream inside))
                             (inner
                              (indenting-output (stream outer)
                                (indenting-output (stream inner)
                                  (write-items stream inside))))
                             (t
                              (indenting-output (stream outer)
                                (write-items stream inside))))
                       (write-items stream after)
                       (terpri stream)
                       (write-string "end" stream))))
               (loop for text in (formatting-find-records #'formatting-text-record-p record)
                     for top = (round (formatting-top text))
                     append (loop for character across (formatting-text-string text)
                                  collect (list character top))))))
    (let ((expected (tops nil)) (tops (tops t)))
      (holds (equal expected tops)))))

(defproperty formatting.indenting.text-that-ends-at-the-margin-stays
    ((inner (gen-member nil 0 16)) (before (gen-formatting-word))
     (inside (gen-formatting-items)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let ((inside (remove-if (lambda (item) (member (first item) '(:newline :fresh))) inside)))
    (flet ((end-position (indentation)
             (nth-value 1 (formatting-capture (stream)
                            (write-string before stream)
                            (flet ((write-inside (stream)
                                     (dolist (item inside)
                                       (formatting-write-item stream item))))
                              (cond ((null indentation) (write-inside stream))
                                    (inner
                                     (indenting-output (stream indentation)
                                       (indenting-output (stream inner)
                                         (write-inside stream))))
                                    (t
                                     (indenting-output (stream indentation)
                                       (write-inside stream)))))
                            (values (stream-cursor-position stream))))))
      (let ((end (end-position nil)))
        (holds (formatting-close-p end (end-position end)))))))

(defproperty formatting.indenting.indents-tables
    ((indentation (gen-integer-in 0 60)) (rows (gen-integer-in 1 4))
     (newline-inside (gen-boolean)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (let* ((record (formatting-capture (stream)
                   (indenting-output (stream indentation)
                     (formatting-write-item stream (list :table rows))
                     (when newline-inside
                       (terpri stream)))
                   (unless newline-inside
                     (terpri stream))
                   (write-string "end" stream)))
         (lines (formatting-lines record)))
    (holds (= (1+ rows) (length lines)))
    (loop for (string left) in (butlast lines)
          do (holds (string= "t" string))
             (holds (<= indentation left (+ indentation *formatting-bearing*))))
    (destructuring-bind (string left right) (alexandria:lastcar lines)
      (declare (ignore right))
      (holds (string= "end" string))
      (holds (<= 0 left *formatting-bearing*)))))

;;; Text of two sizes, presentations and tables in filled and indented output. Each word ends in a
;;; space, so the end of a piece is a place for a line break.

(defun formatting-pieces-p (pieces)
  (every (lambda (piece)
           (and (consp piece)
                (member (first piece) '(:text :large :presented :presented-large :newline :table))))
         pieces))

(define-generator gen-formatting-pieces
    (&key (kinds '(:text :large :presented :presented-large :newline :table))
          (max-length 6))
  #'formatting-pieces-p
  (list (chain ((kind (apply #'gen-member kinds)))
          (ecase kind
            ((:text :large :presented :presented-large)
             (generator (map (lambda (words) (list kind (format nil "~{~A ~}" (rest words))))
                             (gen-formatting-words))))
            (:newline (generator (tuple :newline)))
            (:table (generator (tuple :table (gen-integer-in 1 4))))))
        :max-length max-length))

(defmacro with-formatting-size ((stream large-p) &body body)
  `(if ,large-p
       (with-text-size (,stream 30) ,@body)
       (progn ,@body)))

(defun formatting-piece-large-p (piece)
  (member (first piece) '(:large :presented-large)))

(defun formatting-write-piece (stream piece)
  (destructuring-bind (kind &optional contents) piece
    (flet ((write-words (stream)
             (with-formatting-size (stream (formatting-piece-large-p piece))
               (write-string contents stream))))
      (ecase kind
        ((:text :large) (write-words stream))
        ((:presented :presented-large)
         (with-output-as-presentation (stream 1 'integer) (write-words stream)))
        ((:newline :table) (formatting-write-item stream piece))))))

(defun formatting-write-pieces (stream pieces)
  (dolist (piece pieces)
    (formatting-write-piece stream piece)))

(defun formatting-text-places (record)
  "The string, the left edge and the top of each text in RECORD."
  (loop for text in (formatting-find-records #'formatting-text-record-p record)
        for string = (formatting-text-string text)
        unless (string= string "")
          collect (list string (formatting-left text) (formatting-top text))))

(defproperty formatting.filling.indentation-moves-the-lines
    ((indentation (gen-integer-in 0 60)) (width (gen-integer-in 130 260))
     (outside (gen-boolean)) (pieces (gen-formatting-pieces)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let ((expected (formatting-text-places
                   (formatting-capture (stream)
                     (filling-output (stream :fill-width width)
                       (formatting-write-pieces stream pieces)))))
        (places (formatting-text-places
                 (formatting-capture (stream)
                   (if outside
                       (indenting-output (stream indentation)
                         (filling-output (stream :fill-width width)
                           (formatting-write-pieces stream pieces)))
                       (filling-output (stream :fill-width width)
                         (indenting-output (stream indentation)
                           (formatting-write-pieces stream pieces))))))))
    (holds (equal (mapcar #'first expected) (mapcar #'first places)))
    (loop for (string x y) in expected
          for (nil left top) in places
          do (holds (formatting-close-p (+ x indentation) left 1/100)
                    "the left edge of ~S" string)
             (holds (formatting-close-p y top 1/100) "the top of ~S" string))))

(defproperty formatting.filling.breaks-between-words-of-two-sizes
    ((width (gen-integer-in 130 260))
     (pieces (gen-formatting-pieces :kinds '(:text :large :presented :presented-large))))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let ((expected (loop for piece in pieces
                        for large-p = (formatting-piece-large-p piece)
                        append (loop for word in (formatting-split (second piece) #\space)
                                     collect (cons word large-p)))))
    (multiple-value-bind (record widths space)
        (formatting-capture (stream)
          (filling-output (stream :fill-width width)
            (formatting-write-pieces stream pieces))
          (values (loop for (word . large-p) in expected
                        collect (with-formatting-size (stream large-p)
                                  (values (stream-string-width stream word))))
                  (with-formatting-size (stream t)
                    (values (stream-string-width stream " ")))))
      (let ((lines '()) (right 0))
        (dolist (text (formatting-find-records #'formatting-text-record-p record))
          (when (or (null lines) (< (formatting-left text) (- right *formatting-bearing*)))
            (push '() lines))
          (setf right (formatting-right text))
          (alexandria:appendf (first lines)
                              (formatting-split (formatting-text-string text) #\space)))
        (setf lines (reverse lines))
        (classify (if (rest lines) :broken :one-line))
        (holds (equal (mapcar #'car expected)
                      (apply #'append lines)))
        (loop for (words . more) on lines
              for line-width = (loop repeat (length words) sum (pop widths))
              for slack = (* (1+ (length words)) (+ space *formatting-bearing*))
              do (holds (<= line-width (+ width *formatting-bearing*)) "the line ~S" words)
                 (when more
                   (holds (> (+ line-width (first widths) slack) width)
                          "~S has room for another word" words)))))))

(defproperty formatting.indenting.lines-have-the-height-of-their-text
    ((wrappers (list (gen-member :indented :presented) :max-length 3))
     (before (gen-formatting-pieces :kinds '(:text :large :presented-large :newline) :max-length 4))
     (inside (gen-formatting-pieces :kinds '(:text :large :presented-large :newline)
                                    :max-length 4))
     (after (gen-formatting-pieces :kinds '(:text :large :presented-large :newline) :max-length 4)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (labels ((write-wrapped (stream wrappers)
             (if (null wrappers)
                 (formatting-write-pieces stream inside)
                 (ecase (first wrappers)
                   (:indented (indenting-output (stream 7)
                                (write-wrapped stream (rest wrappers))))
                   (:presented (with-output-as-presentation (stream 1 'integer)
                                 (write-wrapped stream (rest wrappers))))))))
    (multiple-value-bind (record small large spacing)
        (formatting-capture (stream)
          (with-end-of-line-action (stream :allow)
            (formatting-write-pieces stream before)
            (write-wrapped stream wrappers)
            (formatting-write-pieces stream after)
            (finish-output stream))
          (flet ((metrics (large-p)
                   (with-formatting-size (stream large-p)
                     (multiple-value-bind (width height right descent)
                         (climi::text-metrics stream "a")
                       (declare (ignore width right))
                       (list (- height descent) descent)))))
            (values (metrics nil) (metrics t) (stream-vertical-spacing stream))))
      (let* ((lines (loop with pieces = (append before inside after)
                          for end = (position :newline pieces :key #'first)
                          collect (subseq pieces 0 end)
                          while end
                          do (setf pieces (nthcdr (1+ end) pieces))))
             (expected
               (loop with top = 0
                     for line in lines
                     for (ascent descent) = (if (some #'formatting-piece-large-p line) large small)
                     append (loop for piece in line
                                  for (own-ascent) = (if (formatting-piece-large-p piece)
                                                         large
                                                         small)
                                  append (make-list (length (second piece))
                                                    :initial-element
                                                    (- (+ top ascent) own-ascent)))
                     do (incf top (+ ascent descent spacing))))
             (tops (loop for (string nil top) in (formatting-text-places record)
                         append (make-list (length string) :initial-element top))))
        (classify (min 4 (length lines)))
        (holds (= (length expected) (length tops)))
        (holds (every (lambda (a b) (formatting-close-p a b 1/100)) expected tops))))))

;;; Textual lists

(defun formatting-textual-list-model (items separator conjunction)
  (with-output-to-string (stream)
    (loop for (item . more) on items
          do (write-string item stream)
             (when more
               (write-string (or separator ", ") stream)
               (when (and conjunction (null (rest more)))
                 (write-string conjunction stream)
                 (write-string " " stream))))))

(defproperty formatting.textual-list.matches-the-specification
    ((items (list (gen-string-of "ab,"))) (vector (gen-boolean))
     (separator (gen-member nil "; " "" "/")) (conjunction (gen-member nil "and" "or")))
    (:suite :mcclim.properties.formatting)
  (classify (min 3 (length items)))
  (holds (string= (formatting-textual-list-model items separator conjunction)
                  (with-output-to-string (stream)
                    (apply #'format-textual-list
                           (if vector (coerce items 'vector) items)
                           #'write-string :stream stream
                           (append (when separator (list :separator separator))
                                   (when conjunction (list :conjunction conjunction))))))))

;;; Text size

(defproperty formatting.text-size.widths-add-up
    ((a (gen-ascii-string)) (b (gen-ascii-string)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (let ((parts (+ (stream-string-width stream a) (stream-string-width stream b)))
          (whole (stream-string-width stream (concatenate 'string a b))))
      (holds (formatting-close-p parts whole *formatting-bearing*)))))

(defproperty formatting.text-size.newlines-restart-the-line
    ((words (gen-formatting-words)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (multiple-value-bind (final widest)
        (stream-string-width stream (formatting-join (rest words) (string #\newline)))
      (let ((widths (loop for word in (rest words)
                          collect (stream-string-width stream word))))
        (holds (formatting-close-p final (alexandria:lastcar widths) *formatting-bearing*))
        (holds (formatting-close-p widest (reduce #'max widths) *formatting-bearing*))))))

(defproperty formatting.text-size.cursor-advances-by-the-width
    ((string (gen-ascii-string)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (let ((width (stream-string-width stream string))
          (delta (nth-value 2 (text-size stream string))))
      (write-string string stream)
      (finish-output stream)
      (let ((advance (stream-cursor-position stream)))
        (holds (= advance width))
        (holds (= advance delta))))))

(defun formatting-measures (stream string style character-style)
  "All that STREAM tells about STRING in STYLE, or in the current style, and about
CHARACTER-STYLE."
  (append (multiple-value-list (text-size stream string :text-style style))
          (multiple-value-list (climb:text-bounding-rectangle* stream string :text-style style))
          (list (text-style-ascent character-style stream)
                (text-style-descent character-style stream)
                (text-style-height character-style stream)
                (text-style-width character-style stream)
                (stream-character-width stream #\W character-style))))

(defproperty formatting.text-size.recording-changes-nothing
    ((string (gen-ascii-string)) (outer (gen-text-style)) (inner (gen-text-style))
     (argument (frequency (1 nil) (2 (gen-text-style)))))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (with-text-style (stream (realize outer))
      (with-text-style (stream (realize inner))
        (write-string "x" stream)
        (let* ((style (when argument (realize argument)))
               (whole-style (merge-text-styles style (climi::medium-merged-text-style stream)))
               (recorded (formatting-measures stream string style whole-style))
               (position (stream-cursor-position stream)))
          (holds (stream-recording-p stream))
          (holds (equalp recorded
                         (with-output-recording-options (stream :record nil :draw t)
                           (formatting-measures stream string whole-style whole-style))))
          (holds (= position (stream-cursor-position stream))))))))

(defproperty formatting.character-width.is-the-advance
    ((character (gen-member #\W #\M #\i #\j #\f #\Space #\Newline)) (current (gen-text-style))
     (argument (gen-text-style)) (face-only (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (with-text-style (stream (realize current))
      (let* ((whole-style (merge-text-styles (realize argument)
                                             (climi::medium-merged-text-style stream)))
             (style (if face-only (make-text-style nil :bold nil) whole-style)))
        (flet ((advance (sheet text style)
                 (nth-value 2 (text-size sheet text :text-style style))))
          (holds (= (climb:text-style-character-width style stream character)
                    (advance stream (string character) style)))
          (holds (= (text-style-width whole-style stream) (advance stream "M" whole-style)))
          (unless (eql character #\Newline)
            (climi::with-metrics-medium (medium stream)
              (holds (= (climb:text-style-character-width whole-style medium character)
                        (advance medium (string character) whole-style))))))))))

(defproperty formatting.page.text-starts-at-the-margins
    ((width (gen-integer-in 1 60)) (height (gen-integer-in 1 60))
     (margins (tuple (gen-integer-in 0 20) (gen-integer-in 0 20)
                     (gen-integer-in 0 20) (gen-integer-in 0 20)))
     (action (gen-member :wrap :wrap* :allow :scroll))
     (string (gen-ascii-string)))
    (:suite :mcclim.properties.formatting)
  (destructuring-bind (left top right bottom) margins
    (with-output-to-drawing-stream (stream :raster :pattern :width width :height height)
      (setf (climi::stream-text-margins stream) `(:left (:absolute ,left) :top (:absolute ,top)
                                                  :right (:relative ,right)
                                                  :bottom (:relative ,bottom))
            (stream-end-of-line-action stream) action)
      (holds (equal (list left top)
                    (multiple-value-list (climi::stream-cursor-initial-position stream))))
      (setf (stream-cursor-position stream) (climi::stream-cursor-initial-position stream))
      (write-string string stream)
      (finish-output stream)
      (multiple-value-bind (x y) (stream-cursor-position stream)
        (holds (<= left x))
        (holds (<= top y (+ top (* (1+ (length string))
                                   (+ (stream-line-height stream)
                                      (stream-vertical-spacing stream))))))))))

;;; The work for one piece of text

(defun formatting-count-calls (name countp function)
  "Call FUNCTION. Return how often NAME was called with arguments that satisfy COUNTP."
  (let ((count 0))
    (sb-int:encapsulate name 'formatting-count
                        (lambda (original &rest arguments)
                          (when (apply countp arguments) (incf count))
                          (apply original arguments)))
    (unwind-protect (funcall function)
      (sb-int:unencapsulate name 'formatting-count))
    count))

(defproperty formatting.text.a-piece-is-measured-twice
    ((words (list (gen-formatting-word) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (setf (stream-end-of-line-action stream) :allow)
    (flet ((draw ()
             (with-output-to-output-record (stream)
               (loop for word in words
                     for face = :roman then (if (eq face :roman) :bold :roman)
                     do (with-text-face (stream face)
                          (write-string word stream)))))
           (pages (function)
             (formatting-count-calls 'climi::recompute-page-region (constantly t) function)))
      (draw)
      (let ((measured (formatting-count-calls 'climb:text-bounding-rectangle*
                                              (lambda (medium &rest arguments)
                                                (declare (ignore arguments))
                                                (typep medium 'medium))
                                              #'draw)))
        (holds (<= measured (1+ (* 2 (length words)))) "~D for ~D pieces" measured (length words)))
      (setf (climi::stream-text-margins stream) '(:left (:absolute 3)))
      (let ((other-margins (pages #'draw)) (same-margins 0))
        (with-output-to-output-record (stream)
          (stream-cursor-position stream)
          (setf same-margins (pages #'draw)))
        (holds (<= other-margins 2) "the page was computed ~D times" other-margins)
        (holds (zerop same-margins) "the page was computed ~D times again" same-margins)))))

;;; Where a long text is broken, and the work for it

(defun formatting-write-line-piece (stream piece)
  (destructuring-bind (kind contents) piece
    (ecase kind
      (:text (write-string contents stream))
      (:characters (map nil (lambda (character) (write-char character stream)) contents))
      (:large (with-text-size (stream 30) (write-string contents stream)))
      (:image (climi::stream-write-object
               stream (with-output-to-output-record (stream)
                        (draw-rectangle* stream 0 0 contents 10)))))))

(defun formatting-call-searching-all-text (function)
  "Call FUNCTION while each line is measured to the end of the text and halved from there."
  (sb-int:encapsulate 'climi::search-line-end 'formatting-old-search
                      (lambda (original start end step advance limit)
                        (declare (ignore original step))
                        (climi::bisect start end
                                       (lambda (index) (<= (funcall advance index) limit)))))
  (sb-int:encapsulate 'climi::text-exceeds-line-p 'formatting-old-search
                      (lambda (original stream cursor record start)
                        (declare (ignore original))
                        (nth-value 8 (climi::stream-cursor-motion stream cursor record
                                                                  :start start :end nil
                                                                  :line-offset
                                                                  (climi::stream-text-offset
                                                                   stream cursor)))))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::search-line-end 'formatting-old-search)
    (sb-int:unencapsulate 'climi::text-exceeds-line-p 'formatting-old-search)))

(defun formatting-broken-places (pieces width direction action step)
  "The place and size of each part on the lines, and the cursor at the end."
  (let ((climi::*line-break-step* step))
    (multiple-value-bind (record x y)
        (formatting-capture (stream)
          (setf (stream-text-margin stream) width
                (climi::stream-line-direction stream) direction
                (climb:medium-line-direction stream) direction
                (stream-end-of-line-action stream) action
                (stream-cursor-position stream)
                (climi::stream-cursor-initial-position stream))
          (dolist (piece pieces)
            (formatting-write-line-piece stream piece))
          (climi::stream-close-text-output-record stream)
          (stream-cursor-position stream))
      (let ((parts '()))
        (labels ((visit (record)
                   (if (plusp (output-record-count record))
                       (map-over-output-records #'visit record)
                       (push (list (when (typep record 'climi::draw-text-output-record)
                                     (copy-seq (slot-value record 'climi::string)))
                                   (multiple-value-list (bounding-rectangle* record)))
                             parts))))
          (visit record))
        (list x y (reverse parts))))))

(defun formatting-parts-on-one-line-p (parts direction)
  (loop for ((nil (left)) (nil (next-left))) on parts
        always (or (null next-left)
                   (if (eq direction :left-to-right) (<= left next-left) (>= left next-left)))))

(defproperty formatting.text.a-line-ends-where-a-search-of-all-text-ends-it
    ((pieces (list (frequency (4 (tuple :text (gen-formatting-word #.(format nil "abcd ~C" #\Tab))))
                              (1 (tuple :large (gen-formatting-word "ab ")))
                              (1 (tuple :image (gen-integer-in 1 60))))
                   :min-length 1 :max-length 40))
     (width (gen-integer-in 5 260))
     (direction (gen-member :left-to-right :right-to-left))
     (action (gen-member :wrap :wrap*))
     (step (gen-member 1 2 3 7 16 128)))
    (:suite :mcclim.properties.formatting)
  (let ((expected (formatting-call-searching-all-text
                   (lambda () (formatting-broken-places pieces width direction action step)))))
    (classify (if (formatting-parts-on-one-line-p (third expected) direction)
                  :one-line :broken))
    (holds (equal expected (formatting-broken-places pieces width direction action step)))))

(defun formatting-measured-characters (count)
  "How many characters are measured to write a text of COUNT words on short lines."
  (let ((text (apply #'concatenate 'string (loop repeat count collect "abcdefg ")))
        (measured 0))
    (formatting-capture (stream)
      (setf (stream-text-margin stream) 200
            (stream-end-of-line-action stream) :wrap*)
      (formatting-count-calls 'climb:text-bounding-rectangle*
                              (lambda (medium string &key (start 0) end &allow-other-keys)
                                (when (typep medium 'medium)
                                  (incf measured (- (or end (length string)) start))))
                              (lambda ()
                                (write-string text stream)
                                (climi::stream-close-text-output-record stream))))
    measured))

(defproperty formatting.text.a-long-text-is-measured-in-proportion
    ((count (gen-integer-in 200 400)))
    (:suite :mcclim.properties.formatting :cost :heavy)
  (let ((once (formatting-measured-characters count))
        (twice (formatting-measured-characters (* 2 count))))
    (holds (plusp once))
    (holds (< twice (* 5/2 once)) "~D characters for ~D words, ~D for twice as many"
           once count twice)))

(defproperty formatting.text.the-search-for-a-line-end-is-a-bisection
    ((widths (list (gen-integer-in 0 40) :min-length 1 :max-length 60))
     (limit (gen-integer-in 0 600))
     (step (gen-member 1 2 3 7 16 128)))
    (:suite :mcclim.properties.formatting)
  (let ((tests 0) (count (length widths)))
    (flet ((advance (index)
             (incf tests)
             (reduce #'+ widths :end index)))
      (let ((expected (climi::bisect 0 count (lambda (index) (<= (advance index) limit)))))
        (setf tests 0)
        (holds (= expected (climi::search-line-end 0 count step #'advance limit)))
        (holds (<= tests (* 3 (1+ (integer-length count)))) "~D tests" tests)))))

;;; The search for the end of a line relies on this.
(defproperty formatting.text.more-text-does-not-move-the-cursor-back
    ((string (gen-ascii-string)) (left (gen-integer-in -60 60)) (width (gen-integer-in 0 60))
     (family (gen-member :fix :serif :sans-serif))
     (face (gen-member :roman :bold :italic))
     (size (gen-member :normal 7 30)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (loop with style = (make-text-style family face size)
          for end from 0 to (length string)
          for advance = (nth-value 4 (climi::text-metrics stream string :text-style style
                                                                        :start 0 :end end))
          for last = 0 then before
          for before = advance
          do (holds (<= last advance) "~S is shorter than without its last letter"
                    (subseq string 0 end)))
    (let ((picture (with-output-to-output-record (stream)
                     (draw-rectangle* stream left 0 (+ left width) 10))))
      (holds (<= 0 (nth-value 4 (climi::text-metrics stream picture)))))))

;;; Tabs

(defun formatting-tabbed (words)
  (formatting-join words (string #\Tab)))

(define-generator gen-formatting-tabbed-words () (lambda (words) (every #'stringp words))
  (list (gen-member "" "a" "WWW" "abcd" "abcdefgh" "i i") :min-length 2 :max-length 6))

(defun formatting-tab-column ()
  (formatting-capture (stream)
    (return-from formatting-tab-column (* 8 (stream-string-width stream "0")))))

(defun formatting-tab-p (string)
  (and string (string= string (string #\Tab))))

(defproperty formatting.text.tabs-lead-to-stops
    ((words (gen-formatting-tabbed-words)) (width (gen-integer-in 120 700))
     (direction (gen-member :left-to-right :right-to-left))
     (action (gen-member :allow :wrap :wrap*)))
    (:suite :mcclim.properties.formatting)
  (let* ((text (formatting-tabbed words))
         (column (formatting-tab-column))
         (places (formatting-broken-places `((:text ,text)) width direction action 128))
         (lines '()))
    (holds (equal places (formatting-broken-places `((:characters ,text)) width direction
                                                   action 128)))
    (holds (string= text (format nil "~{~@[~A~]~}" (mapcar #'first (third places)))))
    (loop for (string (left top right)) in (third places)
          for start = (if (eq direction :left-to-right) left (- width right))
          for end = (if (eq direction :left-to-right) right (- width left))
          do (pushnew top lines)
             (when (formatting-tab-p string)
               (holds (formatting-close-p end (* column (round end column)) 1/100)
                      "~A is no multiple of ~A" end column)
               (holds (< start end))
               (holds (<= end (+ start column 1/100)))
               (unless (or (eq action :allow) (<= start 1/100))
                 (holds (<= end (+ width 1/100))))))
    (classify (if (rest lines) :broken :one-line))))

(defproperty formatting.text.tabs-count-from-the-margin
    ((words (gen-formatting-tabbed-words)) (indentation (gen-integer-in 0 90)))
    (:suite :mcclim.properties.formatting)
  (flet ((edges (indentation)
           (mapcar (lambda (record)
                     (destructuring-bind (left top right bottom) (formatting-edges record)
                       (list (formatting-round (- left indentation)) top
                             (formatting-round (- right indentation)) bottom)))
                   (formatting-find-records
                    #'formatting-text-record-p
                    (formatting-capture (stream)
                      (indenting-output (stream indentation)
                        (write-string (formatting-tabbed words) stream)))))))
    (holds (equal (edges 0) (edges indentation)))))

(defproperty formatting.text.tabs-count-from-the-cell
    ((words (gen-formatting-tabbed-words)) (before (gen-member "a" "abcd" "abcdefghijkl")))
    (:suite :mcclim.properties.formatting)
  (let* ((text (formatting-tabbed words))
         (record (formatting-capture (stream)
                   (formatting-table (stream)
                     (formatting-row (stream)
                       (formatting-cell (stream) (write-string text stream))
                       (formatting-cell (stream) (write-string before stream))
                       (formatting-cell (stream) (write-string text stream))))))
         (cells (formatting-find-records #'cell-output-record-p record)))
    (flet ((widths (cell)
             (mapcar (lambda (record)
                       (formatting-round (- (formatting-right record) (formatting-left record))))
                     (formatting-find-records #'formatting-text-record-p cell))))
      (holds (= 3 (length cells)))
      (holds (equal (widths (first cells)) (widths (third cells)))))))

(defun formatting-call-with-tabbed-line (words function)
  "Call FUNCTION with a stream, the text record of a line with WORDS and its text."
  (formatting-capture (stream)
    (let* ((text (formatting-tabbed words))
           (record (with-output-to-output-record (stream)
                     (setf (stream-end-of-line-action stream) :allow)
                     (write-string text stream)))
           (line (first (formatting-find-records #'text-displayed-output-record-p record))))
      (funcall function stream line text))))

(defproperty formatting.text.a-tab-is-one-character
    ((words (gen-formatting-tabbed-words)))
    (:suite :mcclim.properties.formatting)
  (formatting-call-with-tabbed-line
   words
   (lambda (stream line text)
     (holds (= (length text) (climi::output-record-text-length line)))
     (holds (string= text (climi::text-displayed-output-record-string line)))
     (loop for index from 0 to (length text)
           for x = (climi::position-from-text-index stream line index)
           do (holds (formatting-close-p x (stream-string-width stream text :end index) 1/100)
                     "~D: ~A" index x)
              (when (< index (length text))
                (multiple-value-bind (left top right bottom) (bounding-rectangle* line)
                  (declare (ignore left right))
                  (holds (= index (climi::text-index-from-position
                                   stream line (+ x 1/10) (/ (+ top bottom) 2))))))))))

(defproperty formatting.text.copied-text-keeps-its-tabs
    ((words (gen-formatting-tabbed-words)))
    (:suite :mcclim.properties.formatting)
  (formatting-call-with-tabbed-line
   words
   (lambda (stream line text)
     (multiple-value-bind (left top right bottom) (bounding-rectangle* line)
       (let ((y (/ (+ top bottom) 2)))
         (holds (string= text (climi::mark-text-collect-string
                               stream line (make-point (1- left) y) (make-point (1+ right) y))))))
     (unless (string= "" (first words))
       (holds (string= text (with-output-to-string (output)
                              (copy-textual-output-history stream output nil
                                                           (output-record-parent line)))))))))

(defproperty formatting.text.a-line-may-end-after-a-tab
    ((first (gen-member "a" "abc" "iii")) (second (gen-member "WWWW" "abcdefgh")))
    (:suite :mcclim.properties.formatting)
  (let* ((text (formatting-tabbed (list first second)))
         (width (+ (formatting-tab-column) 10)))
    (flet ((lines (function)
             (mapcar #'first
                     (formatting-lines
                      (formatting-capture (stream)
                        (setf (stream-text-margin stream) width)
                        (funcall function stream))))))
      (let ((broken (list (format nil "~A~C" first #\Tab) second)))
        (holds (equal broken (lines (lambda (stream)
                                      (setf (stream-end-of-line-action stream) :wrap*)
                                      (write-string text stream)))))
        (holds (equal broken (lines (lambda (stream)
                                      (filling-output (stream :fill-width width
                                                              :break-characters '(#\Space #\Tab))
                                        (write-string text stream))))))
        (holds (equal (list text) (lines (lambda (stream)
                                           (filling-output (stream :fill-width width)
                                             (write-string text stream))))))))
    (flet ((filled (&rest options)
             (with-output-to-string (stream)
               (apply #'climi::call-with-filled-output stream
                      (lambda (stream) (write-string text stream)) :fill-width 5 options))))
      (holds (string= text (filled)))
      (holds (string= (format nil "~A~%~A" first second)
                      (filled :break-characters '(#\Space #\Tab)))))))

(defproperty formatting.character-width.a-tab-is-a-column
    ((family (gen-member :fix :serif :sans-serif)) (size (gen-member :small :normal 20)))
    (:suite :mcclim.properties.formatting)
  (let ((style (make-text-style family :roman size)))
    (formatting-capture (stream)
      (holds (formatting-close-p (stream-character-width stream #\Tab style)
                                 (stream-string-width stream (string #\Tab) :text-style style)
                                 1/100)))))
