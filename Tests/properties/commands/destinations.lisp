(cl:in-package #:clim-properties)

;;; Where the output of a command goes

(define-command-table destination-table)

(define-command (com-destination-print :command-table destination-table :name "Print Number"
                                       :provide-output-destination-keyword t)
    ((number 'integer) &key (fail 'boolean :default nil))
  (format t "number ~D" number)
  (when fail
    (error 'client-destination-failure))
  (* 2 number))

(define-condition client-destination-failure (error) ())

(defun destination-print (number class fail &rest initargs)
  "What the command returns, or :FAILED, when its output goes to an instance of CLASS."
  (handler-case (com-destination-print number
                                       :fail fail
                                       :output-destination
                                       (and class (apply #'make-instance class initargs)))
    (client-destination-failure () :failed)))

(defmacro with-destination-file ((file contents) &body body)
  `(uiop:with-temporary-file (:pathname ,file)
     (alexandria:write-string-into-file ,contents ,file :if-exists :supersede)
     ,@body))

(defun destination-file-start (file length)
  (with-open-file (stream file :external-format :latin-1)
    (let ((start (make-string length)))
      (subseq start 0 (read-sequence start stream)))))

(defproperty commands.destination.stream
    ((number (gen-integer-in 0 99)) (given (gen-boolean)) (fail (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :light)
  "The output goes to the stream that is given, and to *STANDARD-OUTPUT* without one."
  (let* ((target (make-string-output-stream))
         (outer (make-string-output-stream))
         (value (let ((*standard-output* outer))
                  (if given
                      (destination-print number 'climb:stream-destination fail
                                         :destination-stream target)
                      (destination-print number nil fail))))
         (text (format nil "number ~D" number)))
    (holds (eql value (if fail :failed (* 2 number))))
    (holds (equal (list (get-output-stream-string target) (get-output-stream-string outer))
                  (if given (list text "") (list "" text))))))

(defproperty commands.destination.file
    ((number (gen-integer-in 0 99)) (old (gen-member "" "old" "an old text that is longer"))
     (fail (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :light)
  "The output replaces the file. A command that fails leaves the file as it was."
  (with-destination-file (file old)
    (holds (eql (destination-print number 'climb:file-destination fail :file file)
                (if fail :failed (* 2 number))))
    (holds (probe-file file))
    (holds (equal (alexandria:read-file-into-string file)
                  (if fail old (format nil "number ~D" number))))))

(defproperty commands.destination.document
    ((number (gen-integer-in 0 99)) (kind (gen-member :pdf :postscript)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (class start)
      (ecase kind
        (:pdf '(clim-pdf::pdf-destination "%PDF-"))
        (:postscript '(clim-postscript::postscript-destination "%!PS-Adobe-")))
    (with-destination-file (file "old")
      (destination-print number class nil :file file)
      (holds (equal start (destination-file-start file (length start)))))))

(defproperty commands.destination.image ((number (gen-integer-in 0 99)))
    (:suite :mcclim.properties.commands)
  (with-destination-file (file "old")
    (destination-print number 'mcclim-raster-image::raster-image-destination nil
                       :file file :file-format "png")
    (holds (equal "PNG" (subseq (destination-file-start file 4) 1)))))

(defproperty commands.destination.typed-name
    ((name (gen-member "PDF File" "Postscript File" "Raster Image File")))
    (:suite :mcclim.properties.commands)
  (let ((destination (accept-from-string 'climb:output-destination
                                         (format nil "~A b.png" name))))
    (holds (equal "b.png" (file-namestring (climb:destination-file destination))))))

(defvar *typed-destination* (make-string-output-stream))

(defproperty commands.destination.typed-in-a-command ((number (gen-integer-in 0 99)))
    (:suite :mcclim.properties.commands)
  (let ((command (accept-from-string
                  '(command :command-table destination-table)
                  (format nil "Print Number ~D :Output-Destination Stream ~
                               clim-properties::*typed-destination*"
                          number))))
    (holds (equal (list 'com-destination-print number) (subseq command 0 2)))
    (holds (eq *typed-destination*
               (climb:destination-stream (getf (cddr command) :output-destination))))))

(defparameter *typed-destinations*
  '(("Stream clim-properties::*typed-destination*" climb:stream-destination)
    ("PDF File b.pdf" clim-pdf::pdf-destination)
    ("Raster Image File b.png" mcclim-raster-image::raster-image-destination)
    ("None" null))
  "Lists of a text and the type of its value.")

(defun typed-command (text typed)
  (let ((type '(command :command-table destination-table)))
    (if typed
        (let ((command nil))
          (with-raster-image (pane :width 900 :height 200)
            (input-type-text pane text)
            (setf command (accept type :stream pane :prompt nil)))
          command)
        (values (accept-from-string type text)))))

(defproperty commands.destination.typed-between-other-arguments
    ((index (gen-integer-in 0 3)) (more (gen-boolean)) (typed (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (text class) (nth index *typed-destinations*)
    (destructuring-bind (name number &key output-destination fail)
        (typed-command (format nil "Print Number 6 :Output-Destination ~A~:[~; :Fail Yes~]"
                               text more)
                       typed)
      (holds (equal '(com-destination-print 6) (list name number)))
      (holds (typep output-destination class))
      (holds (eq more fail)))))

(define-regression commands.destination.typed-between-other-arguments.stream
    commands.destination.typed-between-other-arguments
  0 t nil)

(define-regression commands.destination.typed-between-other-arguments.typed-file
    commands.destination.typed-between-other-arguments
  1 t t)

(define-planted-defect commands.destination-is-read-up-to-a-blank
    (:suite :mcclim.properties.commands :function climi::reads-several-words-p)
  (constantly nil))

(define-regression commands.destination.stream.given commands.destination.stream 3 t nil)

(define-regression commands.destination.stream.none commands.destination.stream 3 nil nil)

(define-regression commands.destination.file.shorter commands.destination.file
  3 "an old text that is longer" nil)

(define-regression commands.destination.file.failure commands.destination.file 3 "old" t)

(define-regression commands.destination.document.pdf commands.destination.document 3 :pdf)

(define-regression commands.destination.document.postscript commands.destination.document
  3 :postscript)

(define-regression commands.destination.image.png commands.destination.image 3)

(define-regression commands.destination.typed-name.pdf commands.destination.typed-name
  "PDF File")

(define-regression commands.destination.typed-in-a-command.stream
  commands.destination.typed-in-a-command 6)

(define-planted-defect commands.destination-is-ignored
    (:suite :mcclim.properties.commands
     :method (climb:invoke-with-standard-output (t climb:stream-destination)))
  (lambda (continuation destination)
    (declare (ignore destination))
    (funcall continuation)))

(define-planted-defect commands.destination-loses-the-old-file
    (:suite :mcclim.properties.commands
     :method (climb:invoke-with-standard-output (t climb:file-destination)))
  (lambda (continuation destination)
    (with-open-file (*standard-output* (climb:destination-file destination)
                                       :direction :output :if-exists :supersede)
      (funcall continuation))))
