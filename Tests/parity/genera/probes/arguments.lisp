(take-results)

(defun failed (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(defun names-argument (operator argument)
  (truth (member argument (flatten-arguments (operator-arguments operator))
                 :test #'string=)))

(defun flatten-arguments (form)
  (cond ((null form) '())
        ((symbolp form) (list (symbol-name form)))
        ((consp form) (append (flatten-arguments (car form)) (flatten-arguments (cdr form))))
        (t '())))

(probe "argument.atomic"
  (let ((n 5))
    (list (clim-sys:atomic-incf n 3) (clim-sys:atomic-decf n 2)
          (clim-sys:atomic-incf n) (clim-sys:atomic-decf n) n)))
(probe "argument.atomic.wrap"
  (let ((n most-positive-fixnum))
    (list (truth (= most-negative-fixnum (clim-sys:atomic-incf n)))
          (truth (= most-positive-fixnum (clim-sys:atomic-decf n))))))

(clim-sys:defresource argument-thing () :constructor (list nil))

(probe "argument.deallocate-resource"
  (multiple-value-bind (object key) (clim-sys:allocate-resource 'argument-thing)
    (multiple-value-bind (other other-key) (clim-sys:allocate-resource 'argument-thing)
      (list (failed #'(lambda ()
                        (clim-sys:deallocate-resource 'argument-thing object other-key)))
            (failed #'(lambda () (clim-sys:deallocate-resource 'argument-thing object key)))
            (failed #'(lambda () (clim-sys:deallocate-resource 'argument-thing object key)))
            (failed #'(lambda () (clim-sys:deallocate-resource 'argument-thing other)))))))

(probe "argument.frame-properties"
  (let ((frame (pane-frame (parity-window))))
    (setf (frame-properties frame) (list :a 1 :b 2))
    (frame-properties frame)))
(probe "argument.find-pane-named"
  (let ((frame (pane-frame (parity-window))))
    (list (truth (find-pane-named frame 'canvas))
          (find-pane-named frame 'missing nil)
          (failed #'(lambda () (find-pane-named frame 'missing))))))

(probe "argument.coordinate"
  (mapcar #'(lambda (direction) (= 5/2 (coordinate 5/2 direction))) '(round floor ceiling)))
(probe "argument.bounding-rectangle"
  (let ((reused (make-bounding-rectangle 0 0 1 1)))
    (list (truth (eq reused (bounding-rectangle (make-rectangle* 1 2 30 40) reused)))
          (multiple-value-list (bounding-rectangle* reused)))))

(define-command-table argument-table)
(define-command (com-argument :command-table argument-table) ((n 'integer)) n)

(probe "argument.command-enabled"
  (let ((frame (pane-frame (parity-window))))
    (list (truth (command-enabled 'com-argument frame))
          (truth (command-enabled 'com-argument frame 'argument-table))
          (truth (command-enabled 'com-missing frame 'argument-table)))))

(probe "argument.stream-line-height"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((style (make-text-style :fix :roman :very-large)))
         (list (truth (< (stream-line-height stream) (stream-line-height stream style)))
               (truth (= (stream-line-height stream) (stream-line-height stream nil))))))))
(probe "argument.stream-character-width"
  (call-with-drawing-stream
   #'(lambda (stream)
       (let ((small (make-text-style :fix :roman :normal))
             (large (make-text-style :fix :roman :very-large)))
         (list (truth (< (stream-character-width stream #\W small)
                         (stream-character-width stream #\W large)))
               (truth (= (stream-character-width stream #\W)
                         (stream-character-width stream #\W nil))))))))

(probe "argument.stream-text-output-record"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((closed (stream-text-output-record stream)))
         (write-string "text" stream)
         (let ((open (stream-text-output-record stream)))
           (stream-close-text-output-record stream t)
           (list closed (truth open) (stream-text-output-record stream)))))))

(probe "argument.erase-output-record"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((records (mapcar #'(lambda (x)
                                  (with-new-output-record (stream)
                                    (draw-rectangle* stream x 10 (+ x 10) 20)))
                              '(10 40 70))))
         (erase-output-record (first records) stream nil 100 50)
         (erase-output-record (rest records) stream)
         (mapcar #'output-record-parent records)))))

(probe "argument.adjust-multiple-columns"
  (call-with-parity-stream
   #'(lambda (stream)
       (let* ((table (formatting-table (stream :x-spacing 10 :y-spacing 4)
                       (dotimes (i 8)
                         (formatting-row (stream)
                           (formatting-cell (stream)
                             (draw-rectangle* stream 0 0 20 10))))))
              (before (bounding-rectangle-width table)))
         (adjust-multiple-columns table stream 2 30)
         (list before (bounding-rectangle-width table))))))

(probe "argument.copy-area"
  (call-with-drawing-stream
   #'(lambda (stream)
       (with-sheet-medium (medium stream)
         (mapcar #'(lambda (function)
                     (failed #'(lambda ()
                                 (copy-area medium 0 0 10 10 20 20 function))))
                 (list boole-1 boole-xor boole-and nil 99))))))
(probe "argument.copy-pixmap"
  (call-with-drawing-stream
   #'(lambda (stream)
       (with-sheet-medium (medium stream)
         (let ((pixmap (copy-to-pixmap medium 0 0 10 10 nil 0 0 boole-1)))
           (prog1 (mapcar #'(lambda (function)
                              (failed #'(lambda ()
                                          (copy-from-pixmap pixmap 0 0 10 10
                                                            medium 20 20 function))))
                          (list boole-1 boole-xor nil))
             (deallocate-pixmap pixmap)))))))

(probe "argument.presentation-type-specifier-p"
  (list (truth (presentation-type-specifier-p 'integer nil))
        (truth (presentation-type-specifier-p 'integer 5))))

(define-presentation-type argument-type ())
(defvar *argument-calls* '())
(define-presentation-method highlight-presentation ((type argument-type) record stream state)
  (declare (ignore record stream))
  (push state *argument-calls*))
(define-presentation-method presentation-refined-position-test
    ((type argument-type) record x y)
  (declare (ignore record y))
  (= x 1))

(probe "argument.presentation-functions"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((record (with-output-as-presentation (stream 1 'integer)
                       (draw-rectangle* stream 0 0 10 10))))
         (setq *argument-calls* '())
         (highlight-presentation record 'argument-type stream :highlight)
         (list *argument-calls*
               (truth (presentation-refined-position-test record 'argument-type 1 5))
               (truth (presentation-refined-position-test record 'argument-type 2 5)))))))

(defun accepted-presentation (stream &rest arguments)
  (let ((record (apply #'accept 'integer :stream stream :prompt nil
                                         :present-p '(argument-type query) arguments)))
    (list (presentation-object record) (presentation-type record))))

(probe "argument.accept.present-p"
  (call-with-parity-stream
   #'(lambda (stream)
       (list (accepted-presentation stream :default 5)
             (accepted-presentation stream)))))
(probe "argument.accept-present-default"
  (call-with-parity-stream
   #'(lambda (stream)
       (presentation-object
        (accept-present-default 'integer stream +textual-view+ 5 t '(argument-type query) 'q
                                :prompt "p" :active-p nil)))))
(probe "argument.present"
  (call-with-parity-stream
   #'(lambda (stream)
       (truth (present 5 'integer :stream stream :prompt "p" :query-identifier 'q
                                  :something-else 1)))))

(probe "argument.menu-item.mnemonic"
  (let ((table (make-command-table nil))
        (result nil))
    (add-menu-item-to-command-table table "Item" :command '(com-argument 1) :mnemonic #\I)
    (map-over-command-table-menu-items
     #'(lambda (name keystroke item)
         (declare (ignore name keystroke))
         (setq result (getf (command-menu-item-options item) :mnemonic)))
     table)
    result))
(probe "argument.display-command-menu"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((frame (pane-frame (parity-window))))
         (list (failed #'(lambda ()
                           (display-command-menu frame stream :command-table 'argument-table)))
               (failed #'(lambda ()
                           (display-command-menu frame stream :command-table 'argument-table
                                                              :nonsense 1))))))))

(define-presentation-to-command-translator argument-translator
    (integer com-argument argument-table :echo nil :maintain-history nil)
    (object)
  (list object))

(probe "argument.translator.options"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((presentation (with-output-as-presentation (stream 5 'integer)
                             (write-string "5" stream)))
             (translator (find-if #'(lambda (translator)
                                      (search "ARGUMENT-TRANSLATOR"
                                              (string-upcase (princ-to-string translator))))
                                  (find-presentation-translators
                                   'integer '(command :command-table argument-table)
                                   'argument-table))))
         (let ((options (nth-value 2 (call-presentation-translator
                                      translator presentation
                                      '(command :command-table argument-table)
                                      (pane-frame (parity-window)) nil stream 0 0))))
           (list (getf options :echo :none) (getf options :maintain-history :none)))))))

(probe "argument.streamless-macros"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((*standard-output* stream))
         (list (filling-output () (write-string "text") 1)
               (with-local-coordinates () 2)
               (with-first-quadrant-coordinates () 3))))))

(probe "argument.timeouts"
  (call-with-parity-window
   #'(lambda (window)
       (stream-clear-input window)
       (list (read-token window :click-only t :timeout 0)
             (menu-command-parser 'argument-table window :timeout 0)
             (length (multiple-value-list (stream-pointer-position window :timeout 0)))))))
(probe "argument.for-accelerator"
  (list (names-argument "COMMAND-LINE-READ-REMAINING-ARGUMENTS-FOR-PARTIAL-COMMAND"
                        "FOR-ACCELERATOR")
        (names-argument "MENU-READ-REMAINING-ARGUMENTS-FOR-PARTIAL-COMMAND"
                        "FOR-ACCELERATOR")))

(probe "argument.note-sheet"
  (call-with-parity-window
   #'(lambda (window)
       (list (failed #'(lambda () (note-sheet-region-changed window :port-did-it t)))
             (failed #'(lambda ()
                         (note-sheet-transformation-changed window :port-did-it t)))))))

(probe "argument.with-look-and-feel-realization"
  (call-with-parity-window
   #'(lambda (window)
       (let* ((frame (pane-frame window))
              (*application-frame* frame)
              (manager (frame-manager frame)))
         (mapcar #'(lambda (pane) (truth (typep pane 'push-button)))
                 (list (with-look-and-feel-realization ()
                         (make-pane 'push-button :label "x"))
                       (with-look-and-feel-realization (manager)
                         (make-pane 'push-button :label "x"))
                       (with-look-and-feel-realization (manager frame)
                         (make-pane 'push-button :label "x"))))))))

(probe "argument.cursor-set-position"
  (let ((cursor (make-instance 'standard-text-cursor)))
    (cursor-set-position cursor 10 20)
    (let ((position (multiple-value-list (cursor-position cursor))))
      (cursor-set-position cursor 30 40 t)
      (list position (multiple-value-list (cursor-position cursor))))))
(probe "argument.suggest"
  (failed #'(lambda () (eval '(suggest "one" 1)))))

(probe "argument.suggest.presentation-type"
  (flet ((generated (&rest arguments)
           (complete-from-generator "ab"
                                    #'(lambda (string suggester)
                                        string
                                        (apply suggester arguments))
                                    nil)))
    (list (multiple-value-list (generated "abc" 1 'integer))
          (failed #'(lambda () (generated "abc" 1 'integer 2))))))

(take-results)
