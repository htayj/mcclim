(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.genera-arguments
  :in :mcclim.ledger)

(define-command-table genera-arguments-table)
(define-command (com-genera-arguments :command-table genera-arguments-table) ())

(define-application-frame genera-arguments-frame ()
  ()
  (:panes (plain :application :scroll-bars nil))
  (:layouts (default plain)))

(test ledger.genera-arguments.frame-properties
  "Without a property the accessor reads and replaces the whole property list."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (setf (frame-properties frame) (list :a 1 :b 2))
    (is (equal '(:a 1 :b 2) (frame-properties frame)))
    (is (= 2 (frame-properties frame :b)))
    (setf (frame-properties frame :b) 3)
    (is (equal '(:a 1 :b 3) (frame-properties frame)))))

(test ledger.genera-arguments.port-properties
  "Without an indicator the accessor reads and replaces the whole property list."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let* ((port (port frame))
           (old (port-properties port)))
      (is (eq (getf old :frame-managers) (port-properties port :frame-managers)))
      (setf (port-properties port) (list* :x 1 old))
      (is (= 1 (port-properties port :x)))
      (setf (port-properties port :x) 2)
      (is (= 2 (getf (port-properties port) :x)))
      (setf (port-properties port) old)
      (is (null (port-properties port :x))))))

(test ledger.genera-arguments.find-pane-named
  "A missing pane is an error unless ERRORP is false."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (is (eq 'plain (pane-name (find-pane-named frame 'plain))))
    (is (eq (find-pane-named frame 'plain) (find-pane-named frame 'plain nil)))
    (is (null (find-pane-named frame 'missing nil)))
    (signals error (find-pane-named frame 'missing t))
    (signals error (find-pane-named frame 'missing))))

(test ledger.genera-arguments.command-enabled
  "The command is looked for in the given table and not in that of the frame."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (is (not (command-enabled 'com-genera-arguments frame)))
    (is (not (null (command-enabled 'com-genera-arguments frame 'genera-arguments-table))))
    (is (not (null (command-enabled 'com-genera-arguments frame
                                    (find-command-table 'genera-arguments-table)))))
    (is (not (command-enabled 'com-missing frame 'genera-arguments-table)))
    (add-command-to-command-table 'com-genera-arguments (frame-command-table frame))
    (unwind-protect
         (progn
           (setf (command-enabled 'com-genera-arguments frame) nil)
           (is (not (command-enabled 'com-genera-arguments frame 'genera-arguments-table)))
           (setf (command-enabled 'com-genera-arguments frame) t)
           (is (not (null (command-enabled 'com-genera-arguments frame
                                           'genera-arguments-table)))))
      (remove-command-from-command-table 'com-genera-arguments (frame-command-table frame)))))

(test ledger.genera-arguments.bounding-rectangle
  "The second argument is filled in and returned."
  (dolist (region (list (make-line* 1 2 30 40) (make-rectangle* 1 2 30 40)))
    (let ((reused (make-bounding-rectangle 0 0 1 1)))
      (is (eq reused (bounding-rectangle region reused)))
      (is (equal '(1 2 30 40) (multiple-value-list (bounding-rectangle* reused))))
      (is (equal '(1 2 30 40) (multiple-value-list (bounding-rectangle* region)))))
    (is (equal '(1 2 30 40)
               (multiple-value-list (bounding-rectangle* (bounding-rectangle region nil)))))))

(test ledger.genera-arguments.coordinate
  "Coordinates are not integers, so that there is nothing to round."
  (dolist (direction '(round floor ceiling))
    (is (= 5/2 (coordinate 5/2 direction)))))

(test ledger.genera-arguments.coordinate-systems
  "The stream may be left out and is then *STANDARD-OUTPUT*."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((*standard-output* (find-pane-named frame 'plain)))
      (flet ((position-of (x y)
               (multiple-value-list
                (transform-position (medium-transformation *standard-output*) x y))))
        (with-translation (t 100 100)
          (is (equal '(1 2) (with-local-coordinates () (position-of 1 2))))
          (is (equal '(6 7) (with-local-coordinates (t 5 5) (position-of 1 2))))
          (is (equal '(1 -2) (with-first-quadrant-coordinates () (position-of 1 2))))
          (is (equal '(6 3) (with-first-quadrant-coordinates (t 5 5) (position-of 1 2)))))))))

(test ledger.genera-arguments.atomic
  "The operators take a place and a delta and return the new value."
  (let ((cell (list 5)))
    (is (= 8 (clim-sys:atomic-incf (car cell) 3)))
    (is (= 6 (clim-sys:atomic-decf (car cell) 2)))
    (is (= 7 (clim-sys:atomic-incf (car cell))))
    (is (= 6 (clim-sys:atomic-decf (car cell))))
    (is (equal '(6) cell))
    (setf (car cell) most-positive-fixnum)
    (is (= most-negative-fixnum (clim-sys:atomic-incf (car cell))))
    (is (= most-positive-fixnum (clim-sys:atomic-decf (car cell)))))
  (let ((calls 0) (cell (list 0)))
    (clim-sys:atomic-incf (car (progn (incf calls) cell)))
    (is (= 1 calls)))
  (when clim-sys:*multiprocessing-p*
    (let* ((count 0)
           (threads (loop repeat 4
                          collect (start-own-process
                                   (lambda ()
                                     (loop repeat 20000 do (clim-sys:atomic-incf count)))))))
      (mapc #'join-own-process threads)
      (is (= 80000 count)))))

(clim-sys:defresource genera-arguments-resource ()
  :constructor (list :fresh))

(test ledger.genera-arguments.deallocate-resource
  "The second value of ALLOCATE-RESOURCE names the object to give back."
  (clim-sys:clear-resource 'genera-arguments-resource)
  (multiple-value-bind (object key)
      (clim-sys:allocate-resource 'genera-arguments-resource)
    (multiple-value-bind (other other-key)
        (clim-sys:allocate-resource 'genera-arguments-resource)
      (is (not (null key)))
      (is (not (eq object other)))
      (signals error
        (clim-sys:deallocate-resource 'genera-arguments-resource object other-key))
      (finishes (clim-sys:deallocate-resource 'genera-arguments-resource object key))
      (signals error
        (clim-sys:deallocate-resource 'genera-arguments-resource object key))
      (is (eq object (clim-sys:allocate-resource 'genera-arguments-resource)))
      (finishes (clim-sys:deallocate-resource 'genera-arguments-resource other))
      (signals error (clim-sys:deallocate-resource 'genera-arguments-resource (list 1))))))

(test ledger.genera-arguments.stream-measures
  "The text style follows the stream or the character, or is a keyword argument."
  (flet ((check (stream)
           (let* ((spec '(:fix :bold 40))
                  (style (parse-text-style spec))
                  (height (+ (text-style-height style stream)
                             (stream-vertical-spacing stream)))
                  (width (climi::text-style-character-width style stream #\W)))
             (is (< (stream-line-height stream) height))
             (is (< (stream-character-width stream #\W) width))
             (dolist (arguments (list (list style) (list spec) (list :text-style style)))
               (is (= height (apply #'stream-line-height stream arguments)))
               (is (= width (apply #'stream-character-width stream #\W arguments))))
             (is (= (stream-line-height stream) (stream-line-height stream nil)))
             (is (= (stream-character-width stream #\W)
                    (stream-character-width stream #\W nil)))
             (signals error (stream-line-height stream style 1))
             (signals error (stream-character-width stream #\W :size 1)))))
    (write-document
     :ps (lambda (stream)
           (check stream)
           (check (make-instance 'standard-encapsulating-stream :stream stream))))))

(test ledger.genera-arguments.text-output-record
  "Without a text style only an open record is returned. A wrapped record is marked."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (stream-close-text-output-record stream)
      (is (null (stream-text-output-record stream)))
      (is (null (stream-text-output-record stream)))
      (dolist (wrapped '(nil t))
        (let ((record (stream-text-output-record stream (medium-text-style stream))))
          (write-string "text" stream)
          (is (eq record (stream-text-output-record stream)))
          (stream-close-text-output-record stream wrapped)
          (is (eq wrapped (climi::text-output-record-wrapped-p record)))
          (is (null (stream-text-output-record stream))))))))

(test ledger.genera-arguments.erase-output-record
  "The offsets move the area to repaint. A list of records is erased at once."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (labels ((draw (x)
                 (with-new-output-record (stream)
                   (draw-rectangle* stream x 10 (+ x 10) 20)))
               (dirty (record &rest offsets)
                 (climi::stream-pop-dirty-region stream)
                 (climi::with-stream-history-locked (stream :erase)
                   (apply #'erase-output-record record stream t offsets)
                   (multiple-value-list
                    (bounding-rectangle* (climi::stream-dirty-region stream)))))
               (moved (edges dx dy)
                 (mapcar #'+ edges (list dx dy dx dy))))
        (let ((edges (dirty (draw 10))))
          (is (equal (moved edges 100 0) (dirty (draw 10) 100)))
          (is (equal (moved edges 100 50) (dirty (draw 10) 100 50))))
        (let ((records (list (draw 10) (draw 40))))
          (erase-output-record records stream)
          (is (every #'null (mapcar #'output-record-parent records)))
          (signals error (erase-output-record records stream))
          (finishes (erase-output-record records stream nil)))))))

(defun make-ledger-updating-record (stream unique-id)
  (updating-output (stream :unique-id unique-id :id-test #'equal)
    (draw-rectangle* stream 0 0 10 10)))

(test ledger.genera-arguments.cache-output-record
  "The ids are compared with the given test, and a second record for one id is an error."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (first (make-ledger-updating-record stream (list 1)))
           (second (make-ledger-updating-record stream (list 2))))
      (flet ((find-record (cache id test)
               (find-cached-output-record cache nil t :unique-id id :unique-id-test test)))
        (dolist (arguments (list nil (list #'equal)))
          (let ((cache (make-ledger-updating-record stream (list :cache arguments))))
            (apply #'cache-output-record cache first (list :id) arguments)
            (is (eq first (climi::get-from-map cache (list :id) #'equal)))
            (finishes (apply #'cache-output-record cache first (list :id) arguments))
            (signals error (find-cached-output-record cache nil t :unique-idd :id))
            (signals error (apply #'cache-output-record cache second (list :id) arguments))
            (handler-bind ((error #'continue))
              (apply #'cache-output-record cache second (list :id) arguments))
            (is (eq second (climi::get-from-map cache (list :id) #'equal)))))
        (let ((cache (make-ledger-updating-record stream :eq-cache)))
          (cache-output-record cache first (list :id) #'eq)
          (finishes (cache-output-record cache second (list :id) #'eq))
          (is (null (find-record stream (list :id) #'equal))))))))

(test ledger.genera-arguments.propagate-output-record-changes-p
  "The old rectangle is by default the one the child had before."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (child (make-ledger-updating-record stream :child))
           (parent (output-record-parent child)))
      (setf (rectangle-edges* (climi::old-bounds child)) (bounding-rectangle* child))
      (is (not (propagate-output-record-changes-p parent child :change)))
      (is (not (propagate-output-record-changes-p parent child :change nil)))
      (setf (rectangle-edges* (climi::old-bounds child)) (values 0 0 1 1))
      (is (not (null (propagate-output-record-changes-p parent child :change)))))))

(test ledger.genera-arguments.adjust-multiple-columns
  "The arguments take the place of the options of the table."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (flet ((positions (options &rest arguments)
               (let* ((table (formatting-table (stream :x-spacing 0 :y-spacing 0)
                               (dotimes (i 8)
                                 (formatting-row (stream)
                                   (formatting-cell (stream)
                                     (draw-rectangle* stream 0 0 20 14))))))
                      (cells '()))
                 (setf (slot-value table 'climi::multiple-columns) (getf options :columns)
                       (slot-value table 'climi::multiple-columns-x-spacing)
                       (getf options :spacing 8))
                 (apply #'adjust-multiple-columns table stream arguments)
                 (map-over-table-elements
                  (lambda (row)
                    (map-over-row-cells
                     (lambda (cell)
                       (push (multiple-value-list (output-record-position cell)) cells))
                     row))
                  table :row)
                 (let ((origin (reduce (lambda (a b) (mapcar #'min a b)) cells)))
                   (sort (mapcar (lambda (cell) (mapcar #'- cell origin)) cells)
                         (lambda (a b)
                           (or (< (first a) (first b))
                               (and (= (first a) (first b)) (< (second a) (second b))))))))))
        (let ((two (positions '(:columns 2)))
              (wide (positions '(:columns 3 :spacing 30))))
          (is (equal '(28 0) (fifth two)))
          (is (equal two (positions '(:columns 4) 2)))
          (is (equal wide (positions '() 3 30)))
          (is (equal wide (positions '(:columns 3) nil 30)))
          (is (equal (positions (list :columns 2
                                      :spacing (* 2 (stream-character-width stream #\M))))
                     (positions '(:columns 2) nil '(2 :character)))))))))

(test ledger.genera-arguments.copy-functions
  "The function combines the source with the destination."
  (let ((red #xFF0000) (white #xFFFFFF) (old #x00FFFF))
    (flet ((copied (copy)
             (let ((image (with-output-to-drawing-stream (stream :raster :pattern
                                                                  :width 40 :height 40)
                            (draw-rectangle* stream 0 0 40 40 :ink +white+)
                            (draw-rectangle* stream 0 0 10 10 :ink +red+)
                            (draw-rectangle* stream 10 0 20 10 :ink +cyan+)
                            (with-sheet-medium (medium stream)
                              (funcall copy medium)))))
               (let ((array (climi::pattern-array image)))
                 (is (= #xFF (ldb (byte 8 24) (aref array 5 15))))
                 (list (ldb (byte 24 0) (aref array 5 15))
                       (ldb (byte 24 0) (aref array 5 25)))))))
      (dolist (function (list boole-1 boole-2 boole-xor boole-and boole-ior boole-andc2
                              boole-c1 boole-clr boole-set))
        (flet ((expected (destination)
                 (ldb (byte 24 0) (boole function red destination))))
          (is (equal (list (expected old) white)
                     (copied (lambda (medium)
                               (copy-area medium 0 0 10 10 10 0 function))))
              "COPY-AREA with ~s" function)
          (is (equal (list (expected old) (expected white))
                     (copied (lambda (medium)
                               (let ((pixmap (copy-to-pixmap medium 0 0 10 10)))
                                 (copy-from-pixmap pixmap 0 0 10 10 medium 10 0 function)
                                 (copy-from-pixmap pixmap 0 0 10 10 medium 20 0 function)))))
              "COPY-FROM-PIXMAP with ~s" function)
          (is (equal (list (expected old) white)
                     (copied (lambda (medium)
                               (let ((pixmap (copy-to-pixmap medium 10 0 10 10)))
                                 (copy-to-pixmap medium 0 0 10 10 pixmap 0 0 function)
                                 (copy-from-pixmap pixmap 0 0 10 10 medium 10 0)))))
              "COPY-TO-PIXMAP with ~s" function)))
      (is (equal (list red white)
                 (copied (lambda (medium) (copy-area medium 0 0 10 10 10 0))))))))

(test ledger.genera-arguments.copy-functions.refused
  "Other values are errors, and so is a function that a document can't apply."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (finishes (copy-area stream 0 0 10 10 10 0 boole-xor))
      (dolist (function (list nil 99 'boole-1))
        (signals error (copy-area stream 0 0 10 10 10 0 function))
        (signals error (copy-to-pixmap stream 0 0 10 10 nil 0 0 function)))))
  (write-document
   :pdf (lambda (stream)
          (let ((pixmap (copy-to-pixmap stream 0 0 10 10 nil 0 0 boole-1)))
            (finishes (copy-area stream 0 0 10 10 10 0 boole-1))
            (finishes (copy-from-pixmap pixmap 0 0 10 10 stream 0 0 boole-1))
            (signals error (copy-area stream 0 0 10 10 10 0 boole-xor))
            (signals error (copy-to-pixmap stream 0 0 10 10 pixmap 0 0 boole-xor))
            (signals error (copy-from-pixmap pixmap 0 0 10 10 stream 0 0 boole-xor))))))

(define-gesture-name :genera-arguments :keyboard (#\j :control))

(test ledger.genera-arguments.event-matches-gesture-name-p
  "The answer does not depend on the port."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (flet ((event (key-name)
             (make-instance 'key-press-event :sheet (find-pane-named frame 'plain)
                                             :key-name key-name :key-character nil
                                             :x 0 :y 0 :modifier-state +control-key+)))
      (dolist (port (list nil (port frame)))
        (is (not (null (event-matches-gesture-name-p (event :|j|) :genera-arguments port))))
        (is (null (event-matches-gesture-name-p (event :|k|) :genera-arguments port)))))))

(test ledger.genera-arguments.lookup-keystroke-command-item
  "The numeric argument takes the place of its marker in the command."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((table (make-command-table nil))
          (command (list 'com-genera-arguments *numeric-argument-marker*)))
      (add-command-to-command-table 'com-genera-arguments (frame-command-table frame))
      (unwind-protect
           (progn
             (add-keystroke-to-command-table table '(#\j :control) :command command)
             (flet ((lookup (&rest arguments)
                      (apply #'lookup-keystroke-command-item '(#\j :control) table
                             :test #'equal arguments)))
               (is (equal '(com-genera-arguments 1) (lookup)))
               (is (equal '(com-genera-arguments 7) (lookup :numeric-argument 7)))
               (is (equal '(com-genera-arguments 7) (lookup :numeric-arg 7)))))
        (remove-command-from-command-table 'com-genera-arguments
                                           (frame-command-table frame))))))

(test ledger.genera-arguments.queue-rescan
  "An activation rescan first moves the insertion pointer to the end."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (make-instance 'standard-input-editing-stream
                                 :stream (find-pane-named frame 'plain)
                                 :initial-contents "abc")))
      (flet ((pointer-after (inhibit-activation &rest rescan-type)
               (setf (stream-insertion-pointer stream) 1)
               (apply #'queue-rescan stream rescan-type)
               (let ((rescans 0))
                 (handler-bind ((climi::rescan-condition
                                  (lambda (condition)
                                    (declare (ignore condition))
                                    (incf rescans))))
                   (rescan-if-necessary stream inhibit-activation)
                   (rescan-if-necessary stream inhibit-activation))
                 (is (= 1 rescans)))
               (stream-insertion-pointer stream)))
        (is (= 1 (pointer-after nil)))
        (is (= 1 (pointer-after nil t)))
        (is (= 3 (pointer-after nil :activation)))
        (is (= 1 (pointer-after t :activation)))))))

(define-command (com-genera-partial :command-table genera-arguments-table)
    ((first 'integer) (second 'integer))
  (list first second))

(test ledger.genera-arguments.timeouts
  "A token of clicks and a menu command are not waited for longer than the timeout."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (is (eq :timeout (read-token stream :click-only t :timeout 0)))
      (is (null (menu-command-parser 'genera-arguments-table stream :timeout 0)))
      (is (equal (multiple-value-list (stream-pointer-position stream))
                 (multiple-value-list (stream-pointer-position stream :timeout 1)))))))

(test ledger.genera-arguments.for-accelerator
  "The readers of partial commands take the keyword."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain))
          (command '(com-genera-partial 1 2)))
      (is (equal command
                 (menu-read-remaining-arguments-for-partial-command
                  'genera-arguments-table stream command nil :for-accelerator t)))))
  (is (member "FOR-ACCELERATOR"
              (named-arguments 'command-line-read-remaining-arguments-for-partial-command)
              :test #'string=)))

(defclass genera-arguments-sheet (climi::sheet-transformation-mixin climi::basic-sheet)
  ((notes :initform '() :accessor sheet-notes)))

(defmethod note-sheet-region-changed :after ((sheet genera-arguments-sheet) &key port-did-it)
  (push (list :region port-did-it) (sheet-notes sheet)))

(defmethod note-sheet-transformation-changed :after
    ((sheet genera-arguments-sheet) &key port-did-it)
  (push (list :transformation port-did-it) (sheet-notes sheet)))

(test ledger.genera-arguments.port-did-it
  "The notes tell whether the change follows one of the mirror."
  (let ((sheet (make-instance 'genera-arguments-sheet)))
    (flet ((notes (continuation)
             (setf (sheet-notes sheet) '())
             (funcall continuation)
             (reverse (sheet-notes sheet)))
           (change (size)
             (setf (sheet-region sheet) (make-bounding-rectangle 0 0 size size)
                   (sheet-transformation sheet) (make-translation-transformation size 1))))
      (is (equal '((:region nil) (:transformation nil)) (notes (lambda () (change 10)))))
      (is (equal '((:region t) (:transformation t))
                 (notes (lambda ()
                          (let ((climi::*configuration-event-p* sheet))
                            (change 20))))))
      (is (equal '((:region t))
                 (notes (lambda () (note-sheet-region-changed sheet :port-did-it t))))))))

(defvar *genera-arguments-calls* '())

(define-presentation-method highlight-presentation
    ((type genera-arguments-type) record stream state)
  (declare (ignore stream))
  (push (list record state) *genera-arguments-calls*))

(define-presentation-method presentation-refined-position-test
    ((type genera-arguments-type) record x y)
  (push (list record x y) *genera-arguments-calls*)
  (= x 1))

(test ledger.genera-arguments.presentation-functions
  "The functions use the methods of the type they are given."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (record (with-output-as-presentation (stream 1 'integer)
                     (draw-rectangle* stream 0 0 10 10)
                     (draw-rectangle* stream 40 40 50 50)))
           (*genera-arguments-calls* '()))
      (highlight-presentation record 'genera-arguments-type stream :highlight)
      (is (equal (list (list record :highlight)) *genera-arguments-calls*))
      (is (not (null (presentation-refined-position-test record 'genera-arguments-type 1 5))))
      (is (null (presentation-refined-position-test record 'genera-arguments-type 2 5)))
      (is (equal (list record 2 5) (first *genera-arguments-calls*)))
      (is (not (null (presentation-refined-position-test record 'integer 5 5))))
      (is (null (presentation-refined-position-test record 'integer 25 25)))))
  (dolist (environment '(nil 5))
    (is (not (null (presentation-type-specifier-p 'integer environment))))
    (is (null (presentation-type-specifier-p 'no-such-type environment)))))

(test ledger.genera-arguments.menu-item-mnemonic
  "The mnemonic is one of the options of the item."
  (let ((table (make-command-table nil))
        (options '()))
    (add-menu-item-to-command-table table "With" :command '(com-genera-arguments)
                                    :mnemonic #\W)
    (add-menu-item-to-command-table table "Without" :command '(com-genera-arguments))
    (map-over-command-table-menu-items
     (lambda (name keystroke item)
       (declare (ignore keystroke))
       (push (cons name (command-menu-item-options item)) options))
     table)
    (is (eql #\W (getf (rest (assoc "With" options :test #'equal)) :mnemonic)))
    (is (eq :none (getf (rest (assoc "Without" options :test #'equal)) :mnemonic :none)))))

(test ledger.genera-arguments.display-command-menu
  "Other keywords reach DISPLAY-COMMAND-TABLE-MENU, and T is the table of the frame."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain))
          (table (make-command-table 'genera-menu-table :errorp nil)))
      (loop for name in '("One" "Two" "Six")
            do (add-menu-item-to-command-table table name :command '(com-genera-arguments)
                                                          :errorp nil))
      (setf (frame-command-table frame) table)
      (flet ((width (&rest arguments)
               (bounding-rectangle-width
                (with-new-output-record (stream)
                  (apply #'display-command-menu frame stream :n-rows 1 arguments)))))
        (is (< (width :x-spacing 10) (width :x-spacing 100)))
        (is (= (width) (width :command-table t)))
        (is (= (width) (width :command-table table)))
        (is (= (width) (width :command-table 'genera-menu-table)))
        (signals error (width :nonsense 1))))))

(test ledger.genera-arguments.with-look-and-feel-realization
  "The defaults are the application frame and its frame manager."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((manager (frame-manager frame)))
      (dolist (pane (list (with-look-and-feel-realization ()
                            (make-pane 'push-button :label "x"))
                          (with-look-and-feel-realization (manager)
                            (make-pane 'push-button :label "x"))
                          (with-look-and-feel-realization (manager frame)
                            (make-pane 'push-button :label "x"))))
        (is (typep pane 'push-button))
        (is (eq frame (pane-frame pane)))))))

(test ledger.genera-arguments.cursor-set-position
  "The function sets what CURSOR-POSITION returns."
  (let ((cursor (make-instance 'standard-text-cursor)))
    (dolist (arguments '((10 20) (30 40 nil) (5/2 7/2 t)))
      (apply #'cursor-set-position cursor arguments)
      (is (equal (subseq arguments 0 2)
                 (multiple-value-list (cursor-position cursor)))))))

(test ledger.genera-arguments.suggest
  "Outside of COMPLETING-FROM-SUGGESTIONS there is nothing to suggest to."
  (is (not (null (fboundp 'suggest))))
  (handler-case (funcall 'suggest "one" 1)
    (error (condition)
      (is (search "COMPLETING-FROM-SUGGESTIONS" (princ-to-string condition))))
    (:no-error (&rest values)
      (declare (ignore values))
      (fail "SUGGEST did not signal an error"))))

(test ledger.genera-arguments.suggest.presentation-type
  "A suggestion may name the type of its object."
  (flet ((generated (&rest arguments)
           (multiple-value-list
            (complete-from-generator "ab" (lambda (string suggester)
                                            (declare (ignore string))
                                            (apply suggester arguments))
                                     nil))))
    (is (equal '("abc" t 1 1) (subseq (generated "abc" 1 'integer) 0 4)))
    (is (equal (generated "abc" 1) (generated "abc" 1 'integer)))
    (signals error (generated "abc" 1 'integer 2))))

(test ledger.genera-arguments.accept-present-p
  "With :PRESENT-P a presentation of the default takes the place of the input."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (labels ((presented (function &rest arguments)
               (let ((record (apply function arguments)))
                 (list (presentation-object record) (presentation-type record)
                       (truth (find-if (lambda (child)
                                         (and (presentationp child)
                                              (eql 5 (presentation-object child))))
                                       (output-record-children record))))))
             (truth (object) (if object t nil)))
        (let ((present-p '(genera-arguments-type query)))
          (is (equal '(query genera-arguments-type t)
                     (presented #'accept 'integer :stream stream :default 5
                                                  :prompt nil :present-p present-p)))
          (is (equal '(query genera-arguments-type t)
                     (presented #'accept 'integer :stream stream :default 5
                                                  :present-p present-p
                                                  :view +gadget-view+)))
          (is (equal '(query genera-arguments-type nil)
                     (presented #'accept 'integer :stream stream :present-p present-p)))
          (is (equal '(query genera-arguments-type t)
                     (presented #'climi::accept-1 stream 'integer :default 5
                                                                  :present-p present-p
                                                                  :nonsense 1)))
          (is (equal '(query genera-arguments-type t)
                     (presented #'climi::accept-present-default 'integer stream
                                +textual-view+ 5 t present-p 'query
                                :prompt "p" :active-p nil))))))))

(test ledger.genera-arguments.present
  "The arguments of a query and other keywords do not change a presentation."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((record (apply #'present 5 'integer
                         :stream (find-pane-named frame 'plain)
                         '(:prompt "p" :query-identifier q :nonsense 1))))
      (is (eql 5 (presentation-object record)))
      (is (eq 'integer (presentation-type record))))))

(defclass genera-button-view (textual-view) ())

(defvar *genera-button-display* nil)
(defvar *genera-button-views* '())

(defun display-genera-buttons (frame stream)
  (declare (ignore frame))
  (funcall *genera-button-display* stream))

(define-presentation-method present
    (object (type climi::accept-values-command-button) stream (view genera-button-view)
     &key)
  (declare (ignore object))
  (push view *genera-button-views*)
  (write-string "button" stream))

(define-application-frame genera-buttons-frame ()
  ()
  (:menu-bar nil)
  (:command-table (genera-buttons-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-genera-buttons)))
  (:layouts (default dialog)))

(test ledger.genera-arguments.accept-values-command-button
  "The button is presented with the given view."
  (let* ((view (make-instance 'genera-button-view))
         (*genera-button-views* '())
         (*genera-button-display*
           (eval `(lambda (stream)
                    (accept-values-command-button (stream :query-identifier 'plain)
                        "Plain")
                    (accept-values-command-button (stream :view ,view
                                                          :query-identifier 'given)
                        "Given")))))
    (with-ledger-frame (frame 'genera-buttons-frame)
      (redisplay-frame-pane frame (find-pane-named frame 'dialog) :force-p t)
      (is (equal (list view) (remove-duplicates *genera-button-views*))))))

(define-presentation-type genera-history-type () :inherit-from 'integer :history t)
(define-presentation-type genera-history-source ())

(defvar *genera-translator-options* '())
(defvar *genera-histories* nil)

(defmethod frame-maintain-presentation-histories ((frame degraft-frame))
  (or *genera-histories* (call-next-method)))

(define-presentation-translator genera-history-translator
    (genera-history-source genera-history-type degraft-frame :gesture :select)
    (object)
  (values object 'genera-history-type *genera-translator-options*))

(defun genera-history-after-click (options)
  (with-degraft-frame (frame near)
    (let ((*genera-translator-options* options)
          (*genera-histories* t))
      (present-box 7 'genera-history-source near)
      (queue-pointer near 'pointer-button-press-event 5 5 :button +pointer-left-button+)
      (list (within-seconds (5)
              (nth-value 0 (accept 'genera-history-type :stream near :prompt nil)))
            (history-length (climi::presentation-type-history 'genera-history-type))))))

(test ledger.genera-arguments.maintain-history
  "A translator decides whether its object is put on the history."
  (is (equal '(7 1) (genera-history-after-click '())))
  (is (equal '(7 1) (genera-history-after-click '(:maintain-history t))))
  (is (equal '(7 0) (genera-history-after-click '(:maintain-history nil)))))

(test ledger.genera-arguments.maintain-history.translator
  "A command translator hands :MAINTAIN-HISTORY on with :ECHO."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((stream (find-pane-named frame 'plain))
          (table (make-command-table 'genera-translators-table :errorp nil)))
      (flet ((options (&rest options)
               (eval `(define-presentation-to-command-translator genera-to-command
                          (integer com-genera-arguments genera-translators-table ,@options)
                          (object)
                        (progn object '())))
               (nth-value 2 (call-presentation-translator
                             (gethash 'genera-to-command
                                      (climi::translators
                                       (climi::presentation-translators table)))
                             (present 5 'integer :stream stream)
                             `(command :command-table ,table)
                             frame nil stream 0 0))))
        (is (equal '(:echo t :maintain-history t) (options)))
        (is (equal '(:echo t :maintain-history nil) (options :maintain-history nil)))))))

(defvar *genera-drag-cursors* '())

(defun log-genera-drag-cursor (frame presentation stream initial-x initial-y x y state)
  (declare (ignore presentation stream initial-x initial-y x y))
  (when (eq state :highlight)
    (push (sheet-pointer-cursor (frame-top-level-sheet frame)) *genera-drag-cursors*)))

(defun genera-drag-cursors (&rest options)
  (eval `(define-drag-and-drop-translator genera-drag
             (integer string string degraft-frame
              :multiple-window t :finish-on-release t
              :feedback log-genera-drag-cursor ,@options)
             (object)
           object))
  (unwind-protect
       (with-degraft-frame (frame near far)
         (let ((source (present-box 42 'integer near))
               (sheet (frame-top-level-sheet frame))
               (*genera-drag-cursors* '()))
           (setf (sheet-pointer-cursor sheet) :busy)
           (queue-pointer near 'pointer-enter-event 200 200)
           (queue-pointer far 'pointer-motion-event 5 5)
           (queue-pointer near 'pointer-button-release-event 200 200
                          :button +pointer-left-button+)
           (within-seconds (10)
             (climi::invoke-drag-and-drop 'genera-drag 'degraft-frame source 'string
                                          frame nil t near 5 5))
           (list (remove-duplicates *genera-drag-cursors*) (sheet-pointer-cursor sheet))))
    (climi::remove-translator 'degraft-frame 'genera-drag)))

(test ledger.genera-arguments.drag-pointer-cursor
  "The frame has the cursor of the translator while something is dragged."
  (is (equal '((:move) :busy) (genera-drag-cursors)))
  (is (equal '((:lower-right) :busy) (genera-drag-cursors :pointer-cursor :lower-right))))

(defvar *genera-menu* nil)

;;; The graft of the null port has no size to fit a menu to.
(defmethod climi::adjust-menu-size-and-position :around ((menu climi::menu-pane)
                                                         &key &allow-other-keys)
  (unless (eq menu *genera-menu*)
    (call-next-method)))

(test ledger.genera-arguments.menu-choose-from-drawer
  "The menu is hidden afterwards unless :LEAVE-MENU-VISIBLE is true."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (with-menu (menu (find-pane-named frame 'plain))
      (let ((*genera-menu* menu)
            (menu-frame (slot-value menu 'climi::menu-frame))
            (during nil))
        (flet ((state-after (&rest options)
                 (setf during nil)
                 (within-seconds (5)
                   (apply #'menu-choose-from-drawer menu 'integer
                          (lambda (stream type)
                            (present 1 type :stream stream)
                            (queue-thunk stream
                                         (lambda ()
                                           (setf during (frame-state menu-frame))
                                           (signal 'abort-gesture :event :abort))))
                          options))
                 (list during (frame-state menu-frame))))
          (is (equal '(:enabled :disabled) (state-after)))
          (is (equal '(:enabled :enabled)
                     (state-after :leave-menu-visible t :menu-type :popup)))
          (is (equal '(:enabled :disabled) (state-after :leave-menu-visible nil))))))))

(defclass genera-notifier () ())

(defmethod frame-manager ((frame genera-notifier))
  frame)

(defmethod frame-manager-notify-user ((manager genera-notifier) message
                                      &rest options &key &allow-other-keys)
  (list* message options))

(test ledger.genera-arguments.notify-user
  "All options are handed to the frame manager."
  (let ((frame (make-instance 'genera-notifier)))
    (is (equal (list "message" :frame frame :title "title" :nonsense 1)
               (apply #'notify-user frame "message" '(:title "title" :nonsense 1)))))
  (is (equal '("FRAME" "MESSAGE" "&REST" "OPTIONS")
             (mapcar #'symbol-name (sb-introspect:function-lambda-list #'notify-user)))))

(test ledger.genera-arguments.streamless-macros
  "FILLING-OUTPUT and TRACKING-POINTER default to *STANDARD-OUTPUT*."
  (with-degraft-frame (frame near)
    (let ((*standard-output* near))
      (is (eql 1 (eval '(filling-output () (write-string "word") 1))))
      (is (search "word" (with-output-to-string (text)
                                (copy-textual-output-history near text))))
      (queue-pointer near 'pointer-motion-event 30 40)
      (is (eq near (within-seconds (5)
                     (eval '(block nil
                             (tracking-pointer ()
                               (:pointer-motion (&key window) (return window)))))))))))

(defvar *genera-grabs* '())

(defmethod climi::port-grab-pointer :before ((port mcclim-null::null-port) pointer sheet
                                            &key multiple-window)
  (push (list pointer sheet multiple-window) *genera-grabs*))

(test ledger.genera-arguments.with-pointer-grabbed
  "The macro takes the sheet and finds the port and the pointer."
  (with-degraft-frame (frame near)
    (let ((pointer (port-pointer (port near))))
      (flet ((grabs (&rest options)
               (let ((*genera-grabs* '()))
                 (is (eql 1 (handler-bind ((warning #'muffle-warning))
                              (funcall (eval `(lambda (sheet)
                                                (climb:with-pointer-grabbed (sheet ,@options)
                                                  1)))
                                       near))))
                 *genera-grabs*)))
        (is (equal (list (list pointer near nil)) (grabs)))
        (is (equal (list (list pointer near t)) (grabs :multiple-window t)))))))

(define-application-frame genera-scrolling-frame ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :vertical :width 300 :height 200))
  (:layouts (default canvas)))

(defun genera-viewport-after (key-name character modifiers &rest options)
  (with-ledger-frame (frame 'genera-scrolling-frame)
    (let ((canvas (find-pane-named frame 'canvas)))
      (draw-line* canvas 0 0 0 3000)
      (change-space-requirements canvas :height 3000)
      (funcall
       (eval `(lambda (stream event)
                (block nil
                  (with-input-editing (stream :initial-contents "abc" ,@options)
                    (scroll-extent (climi::encapsulating-stream-stream stream) 0 1000)
                    (climi::handle-input-editor-event stream event)
                    (setf (climi::%stream-rescanning-p stream) nil)
                    (redraw-input-buffer stream)
                    (return (nth-value 1 (bounding-rectangle-position
                                          (climi::sheet-visible-region
                                           (climi::encapsulating-stream-stream
                                            stream)))))))))
       canvas
       (make-instance 'key-press-event
                      :sheet canvas :key-name key-name :key-character character
                      :modifier-state (apply #'make-modifier-state modifiers))))))

(test ledger.genera-arguments.scroll-after-motion-commands
  "Without the option a motion leaves the viewport alone; an edit never does."
  (flet ((motion (&rest options)
           (apply #'genera-viewport-after :b #\b '(:control) options))
         (edit (&rest options)
           (apply #'genera-viewport-after :backspace #\Backspace '() options)))
    (is (= 1000 (motion :scroll-after-motion-commands nil)))
    (is (> 1000 (motion :scroll-after-motion-commands t)))
    (is (> 1000 (motion)))
    (is (> 1000 (edit :scroll-after-motion-commands nil)))
    (is (> 1000 (edit :scroll-after-motion-commands t)))))

(test ledger.genera-arguments.pointer-input-rectangle
  "The rectangle starts at the given one, and other keywords are allowed."
  (with-degraft-frame (frame near)
    (flet ((input (&rest arguments)
             (queue-pointer near 'pointer-motion-event 30 40)
             (queue-pointer near 'pointer-button-release-event 30 40
                            :button +pointer-left-button+)
             (let ((result (within-seconds (5)
                             (apply #'clime:pointer-input-rectangle arguments))))
               (if (eq result :timeout)
                   result
                   (multiple-value-list (bounding-rectangle* result)))))
           (corner () (make-rectangle* 10 15 20 25)))
      (is (equal '(10 15 30 40) (input :stream near :rectangle (corner))))
      (is (equal '(10 15 30 40) (input :stream near :rectangle (corner) :nonsense 1)))
      (let ((*standard-input* near))
        (is (equal '(10 15 30 40) (input :rectangle (corner))))))))

(test ledger.genera-arguments.text-style-mapping
  "A window is accepted, and the mapping does not depend on it."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let ((window (find-pane-named frame 'plain))
          (style (make-text-style :fix :roman 13)))
      (write-document
       :pdf (lambda (stream)
              (let ((port (port stream)))
                (is (eq (text-style-mapping port style)
                        (apply #'text-style-mapping port style (list nil window))))
                (is (eq (text-style-mapping port style)
                        (apply #'text-style-mapping port '(:fix :roman 13)
                               (list nil window)))))))
      (finishes (apply #'(setf text-style-mapping) "font" (port window) style
                       (list nil window))))))

(test ledger.text-style-mapping.to-style
  "A style that is mapped to another one has its font, also when that changes later."
  (write-document
   :pdf (lambda (stream)
          (let ((port (port stream))
                (style (make-text-style :fix :roman 13))
                (other (make-text-style :serif :bold 17)))
            (setf (text-style-mapping port style) '(:style :serif :bold 17))
            (is (eq (text-style-mapping port other) (text-style-mapping port style)))
            (setf (text-style-mapping port other) '(:style :sans-serif :roman 9))
            (is (eq (text-style-mapping port '(:sans-serif :roman 9))
                    (text-style-mapping port style)))
            (setf (text-style-mapping port '(:sans-serif :roman 9)) '(:style :fix :roman 13))
            (signals error (text-style-mapping port style))
            (signals error (setf (text-style-mapping port style) '(:style :fix)))
            (signals error (setf (text-style-mapping port style) '(:fix :roman 13)))))))

(test ledger.accept.string-stream
  "ACCEPT leaves the newline or the delimiter that ends its input in the stream, as on Genera."
  (flet ((next (stream type &rest args)
           (handler-case (values (apply #'accept type :stream stream :prompt nil args))
             (parse-error () :error)))
         (remaining (stream)
           (loop for char = (read-char stream nil nil)
                 while char collect char into chars
                 finally (return (coerce chars 'string)))))
    (with-input-from-string (stream (format nil "1~%2~%3"))
      (is (eql 1 (next stream 'integer)))
      (is (eq :error (next stream 'integer)))
      (is (eql #\Newline (read-char stream)))
      (is (eql 2 (next stream 'integer)))
      (is (equal (format nil "~%3") (remaining stream))))
    (with-input-from-string (stream (format nil "ab cd~%ef"))
      (is (equal "ab cd" (next stream 'string)))
      (is (equal (format nil "~%ef") (remaining stream))))
    (with-input-from-string (stream "1,2,3")
      (is (eql 1 (next stream 'integer :delimiter-gestures '(#\,))))
      (is (equal ",2,3" (remaining stream))))
    (with-input-from-string (stream (format nil "~%2"))
      (is (eql 7 (next stream 'integer :default 7)))
      (is (eql 7 (next stream 'integer :default 7)))
      (is (equal (format nil "~%2") (remaining stream))))
    (with-input-from-string (stream (format nil "x~%2"))
      (is (eq :error (next stream 'integer)))
      (is (equal (format nil "~%2") (remaining stream))))))

(test ledger.catch-abort-gestures.format-arguments
  "The first argument is a format string with its arguments, as on Genera."
  (is (equal '(2 3) (multiple-value-list (catch-abort-gestures ("Leave ~A" 1) (values 2 3)))))
  (is (equal "Leave 1"
             (catch-abort-gestures ("Leave ~A" 1)
               (princ-to-string (find-restart 'abort)))))
  (signals error (macroexpand-1 '(catch-abort-gestures "Leave" 1)))
  (signals error (macroexpand-1 '(catch-abort-gestures () 1))))

(test ledger.with-aligned-prompts.computed-keyword
  "The options are evaluated, so the name of one can be computed."
  (let ((key :align-prompts))
    (is (equal '(1 2) (multiple-value-list
                       (with-aligned-prompts (*standard-input* key :right) (values 1 2)))))))
