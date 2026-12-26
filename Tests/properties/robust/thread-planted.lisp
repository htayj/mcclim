(cl:in-package #:clim-properties)

(defun threads-append-unlocked (queue item)
  "The method for simple queues, without the lock of a concurrent one."
  (funcall (sb-mop:method-function
            (find-method #'climi::queue-append '()
                         (list (find-class 'climi::simple-queue) (find-class t))))
           (list queue item) '()))

(defun threads-schedule-unlocked (queue item delay)
  (funcall (sb-mop:method-function
            (find-method #'climi::queue-schedule '()
                         (list (find-class 'climi::schedule-mixin) (find-class t)
                               (find-class t))))
           (list queue item delay) '()))

(define-planted-defect threads.append-takes-no-lock
    (:suite :mcclim.properties.threads
     :method (climi::queue-append (climi::concurrent-queue t)))
  (lambda (queue item)
    (threads-append-unlocked queue item)
    (climi::condition-notify (climi::queue-processes queue))))

(define-planted-defect threads.append-wakes-nobody
    (:suite :mcclim.properties.threads
     :method (climi::queue-append (climi::concurrent-queue t)))
  (lambda (queue item)
    (climi::with-lock-held ((climi::queue-lock queue))
      (threads-append-unlocked queue item))))

(define-planted-defect threads.schedule-takes-no-lock
    (:suite :mcclim.properties.threads
     :method (climi::queue-schedule :around (climi::concurrent-queue t t)))
  (lambda (queue item delay)
    (threads-schedule-unlocked queue item delay)
    (climi::with-lock-held ((climi::queue-lock queue))
      (climi::condition-notify (climi::queue-processes queue)))))

(define-planted-defect threads.schedule-wakes-nobody
    (:suite :mcclim.properties.threads
     :method (climi::queue-schedule :around (climi::concurrent-queue t t)))
  (lambda (queue item delay)
    (climi::with-lock-held ((climi::schedule-queue-lock queue))
      (threads-schedule-unlocked queue item delay))))

(define-planted-defect threads.port-lock-excludes-nobody
    (:suite :mcclim.properties.threads :function climi::port-lock)
  (lambda (port)
    (declare (ignore port))
    (clim-sys:make-recursive-lock "nobody")))

(define-planted-defect threads.commands-hold-the-port
    (:suite :mcclim.properties.threads
     :method (execute-frame-command (climi::standard-application-frame t)))
  (lambda (frame command)
    (climi::with-port-locked ((port frame))
      (call-original frame command))))

(define-planted-defect threads.named-colors-are-not-shared
    (:suite :mcclim.properties.threads :function climi::make-named-color)
  (lambda (name &rest components)
    (let ((climi::*named-colors* (climi::make-shared-table #'equal #'sxhash)))
      (apply #'call-original name components))))

(define-planted-defect threads.destroyed-windows-keep-cursors
    (:suite :mcclim.properties.threads :method (destroy-mirror :after (basic-port t)))
  (lambda (port sheet)
    (declare (ignore port sheet))))

(define-planted-defect threads.cursor-table-is-not-synchronized
    (:suite :mcclim.properties.threads :method (climi::port-cursors (basic-port)))
  (lambda (port)
    (let ((table (slot-value port 'climi::cursors)))
      (if (sb-ext:hash-table-synchronized-p table)
          (setf (slot-value port 'climi::cursors)
                (alexandria:copy-hash-table table))
          table))))

(define-planted-defect threads.fonts-are-found-without-the-lock
    (:suite :mcclim.properties.threads
     :method (climb:text-style-mapping (mcclim-truetype::ttf-port-mixin
                                        climi::standard-text-style)))
  (lambda (port style &rest arguments)
    (or (gethash (climi::parse-text-style* style)
                 (slot-value port 'mcclim-truetype::text-style-cache))
        (apply #'call-original port style arguments))))

(define-planted-defect threads.gestures-are-cached-without-a-lock
    (:suite :mcclim.properties.threads :function climi::gestures-for-pointer-documentation)
  (lambda (name)
    (alexandria:ensure-gethash name climi::*gesture-for-pointer-documetation-cache*
                               (climi::find-gesture name))))

(define-planted-defect threads.translators-are-cached-without-a-lock
    (:suite :mcclim.properties.threads :function climi::cache-translators)
  (lambda (table key translators generation)
    (declare (ignore generation))
    (setf (gethash key (climi::presentation-translators-cache table)) translators)))

;;; The tables of text styles, fonts and glyphs

(define-planted-defect threads.additions-take-no-lock
    (:suite :mcclim.properties.threads :function climi::add-shared-entry)
  (lambda (table key value epoch)
    (if (> (* 4 (1+ (climi::shared-table-count table)))
           (length (climi::shared-table-cells table)))
        (call-original table key value epoch)
        (progn
          (climi::store-in-cells (climi::shared-table-cells table) key
                                 (funcall (climi::shared-table-hash-function table) key) value)
          (incf (climi::shared-table-count table))
          value))))

(define-planted-defect threads.larger-table-loses-an-entry
    (:suite :mcclim.properties.threads :function climi::copy-cells)
  (lambda (table size keep)
    (let ((first (< size 40)))
      (call-original table size (lambda (key value)
                                  (if first
                                      (setf first nil)
                                      (funcall keep key value)))))))

(define-planted-defect threads.changes-do-not-replace
    (:suite :mcclim.properties.threads :function climi::set-shared-entry)
  (lambda (table key value)
    (climi::add-shared-entry table key value (climi::shared-table-epoch table))))

(define-planted-defect threads.old-fonts-are-kept
    (:suite :mcclim.properties.threads :function climi::add-shared-entry)
  (lambda (table key value epoch)
    (declare (ignore epoch))
    (call-original table key value (climi::shared-table-epoch table))))

(define-planted-defect threads.closed-fonts-stay-in-use
    (:suite :mcclim.properties.threads :function climi::remove-shared-entries)
  (lambda (table predicate)
    (declare (ignore table predicate))))

(defun threads-last-one-wins (table key new)
  "Look KEY up, but replace what another process added meanwhile."
  (multiple-value-bind (value found)
      (climi::find-shared-entry table key (funcall (climi::shared-table-hash-function table) key)
                                (climi::shared-table-test table))
    (if found value (climi::set-shared-entry table key (funcall new)))))

(define-planted-defect threads.portable-styles-are-replaced
    (:suite :mcclim.properties.threads :function make-text-style)
  (lambda (family face size)
    (let ((key (climi::text-style-key family face size)))
      (if key
          (threads-last-one-wins climi::*portable-text-styles* key
                                 (lambda () (climi::make-text-style-1 family face size)))
          (call-original family face size)))))

(define-planted-defect threads.extended-styles-are-replaced
    (:suite :mcclim.properties.threads :function make-text-style)
  (lambda (family face size)
    (if (climi::text-style-key family face size)
        (call-original family face size)
        (threads-last-one-wins climi::*extended-text-styles* (list family face size)
                               (lambda () (climi::make-text-style-1 family face size))))))

(define-planted-defect threads.mappings-are-replaced
    (:suite :mcclim.properties.threads
     :method (climb:text-style-mapping :around (climi::port text-style)))
  (lambda (port style &rest arguments)
    (let ((mapping (threads-last-one-wins
                    (climi::port-text-style-mappings port) style
                    (lambda ()
                      (let ((method (find-method #'climb:text-style-mapping '()
                                                 (list (class-of port) (find-class 'text-style))
                                                 nil)))
                        (if method
                            (funcall (sb-mop:method-function method)
                                     (list* port style arguments) '())
                            (apply #'call-original port style arguments)))))))
      (if (climi::mapping-to-style-p mapping)
          (climb:text-style-mapping port (climi::mapped-text-style port style))
          mapping))))

(define-planted-defect threads.glyphs-are-replaced
    (:suite :mcclim.properties.threads :function mcclim-truetype::font-glyph-info)
  (lambda (font code direction)
    (if (eq direction :left-to-right)
        (threads-last-one-wins (slot-value font 'mcclim-truetype::ltr-glyph-info) code
                               (lambda ()
                                 (mcclim-truetype::font-generate-glyph
                                  (mcclim-truetype::font-port font) font code direction)))
        (call-original font code direction))))

(define-planted-defect threads.every-report-moves-the-sheet
    (:suite :mcclim.properties.threads :function climi::%report-of-older-request-p)
  (lambda (sheet region)
    (declare (ignore sheet region))
    nil))

(define-planted-defect threads.layouts-run-at-once
    (:suite :mcclim.properties.threads
     :method (climi::call-with-only-layout (climi::top-level-sheet-pane t t)))
  (lambda (sheet size function)
    (declare (ignore sheet size))
    (funcall function)))

(define-planted-defect threads.a-repeated-layout-uses-old-requirements
    (:suite :mcclim.properties.threads :function climi::forget-space-requirements)
  (lambda (sheet)
    (unless (climi::layout-process (climi::get-top-level-sheet sheet))
      (call-original sheet))))

(define-planted-defect threads.a-throw-leaves-the-layout-running
    (:suite :mcclim.properties.threads
     :method (climi::call-with-only-layout (climi::top-level-sheet-pane t t)))
  (lambda (sheet size function)
    (let ((finished nil))
      (unwind-protect (multiple-value-prog1 (call-original sheet size function)
                        (setf finished t))
        (unless finished
          (setf (climi::layout-process sheet) :gone))))))

(define-planted-defect threads.a-layout-forgets-what-it-asks-for
    (:suite :mcclim.properties.threads
     :method (climi::call-with-only-layout (climi::top-level-sheet-pane t t)))
  (lambda (sheet size function)
    (let ((climi::*most-layouts-within-layouts* 0))
      (handler-bind ((warning #'muffle-warning))
        (call-original sheet size function)))))

(define-planted-defect threads.processes-share-the-state-of-a-stream
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::find-tls-entry)
  (lambda (process table)
    (declare (ignore process))
    (first (clim-sys/dynamic-vars::tls-table-entries table))))

(define-planted-defect threads.ended-processes-stay
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::add-tls-entry)
  (lambda (process table bindings)
    (push (cons process bindings) (clim-sys/dynamic-vars::tls-table-entries table))
    bindings))
