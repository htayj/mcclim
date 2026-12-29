;;; A small keeper of accounts, to read after the manual. It shows a menu bar with
;;; three menus, a table that is redisplayed row by row, a table with bars and a graph,
;;; presentations with a translator, commands with typed arguments and keys, a dialog
;;; in a window of its own, and saving to a file.
;;;
;;; (clim-demo.ledger:run) opens it with a few sample entries,
;;; (clim-demo.ledger:run :file "x") with the entries of a file.

(defpackage #:clim-demo.ledger
  (:use #:clim-lisp #:clim)
  (:export #:ledger #:run))

(in-package #:clim-demo.ledger)

;;; The data

(defclass entry ()
  ((date :initarg :date :accessor entry-date)
   (account :initarg :account :accessor entry-account)
   (amount :initarg :amount :accessor entry-amount)
   (note :initarg :note :initform "" :accessor entry-note)))

(defun entry-values (entry)
  (list (entry-date entry) (entry-account entry) (entry-amount entry) (entry-note entry)))

(defun make-entry (date account amount note)
  (make-instance 'entry :date date :account account :amount amount :note note))

(defun today ()
  (multiple-value-bind (second minute hour day month year) (get-decoded-time)
    (declare (ignore second minute hour))
    (format nil "~4,'0D-~2,'0D-~2,'0D" year month day)))

(defun sample-entries ()
  (list (make-entry "2026-12-01" "income:salary" 2400 "December")
        (make-entry "2026-12-02" "home:rent" -850 "")
        (make-entry "2026-12-03" "food:bread" -4.2 "bakery")
        (make-entry "2026-12-05" "food:market" -31.5 "vegetables, cheese")
        (make-entry "2026-12-09" "home:power" -62 "")
        (make-entry "2026-12-12" "food:bread" -3.9 "")
        (make-entry "2026-12-20" "books" -24 "a manual")))

(defun account-names (entries)
  (sort (remove-duplicates (mapcar #'entry-account entries) :test #'string=) #'string<))

(defun total (entries)
  (reduce #'+ entries :key #'entry-amount))

(defun account-prefix-p (prefix account)
  "Whether ACCOUNT is PREFIX or lies below it, as food:bread lies below food."
  (or (string= prefix "")
      (string= prefix account)
      (and (> (length account) (length prefix))
           (string= prefix account :end2 (length prefix))
           (char= #\: (char account (length prefix))))))

(defun entries-below (prefix entries)
  (remove-if-not (lambda (entry) (account-prefix-p prefix (entry-account entry))) entries))

(defun account-children (prefix entries)
  "The accounts one level below PREFIX."
  (let ((children '())
        (start (if (string= prefix "") 0 (1+ (length prefix)))))
    (dolist (name (account-names (entries-below prefix entries)) (nreverse children))
      (when (> (length name) start)
        (let ((end (or (position #\: name :start start) (length name))))
          (pushnew (subseq name 0 end) children :test #'string=))))))

;;; Reading and writing a file: one list for each entry

(defun save-entries (entries file)
  (with-open-file (stream file :direction :output :if-exists :supersede)
    (with-standard-io-syntax
      (dolist (entry entries)
        (print (entry-values entry) stream)))))

(defun load-entries (file)
  (with-open-file (stream file)
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (loop for values = (read stream nil nil)
              while values
              collect (apply #'make-entry values))))))

;;; The frame

(define-command-table file-commands)
(define-command-table entry-commands)
(define-command-table view-commands)

(define-application-frame ledger ()
  ((entries :initarg :entries :initform '() :accessor entries)
   (filter :initform "" :accessor filter)
   (file :initarg :file :initform nil :accessor file)
   (changed :initform nil :accessor changed-p))
  (:command-table (ledger :inherit-from (file-commands entry-commands view-commands)
                          :menu (("File" :menu file-commands)
                                 ("Entry" :menu entry-commands)
                                 ("View" :menu view-commands))))
  (:menu-bar t)
  (:pointer-documentation t)
  (:panes
   (table :application :display-function 'display-table :incremental-redisplay t
                       :width 520 :height 380)
   (summary :application :display-function 'display-summary :width 400 :height 380
                         :end-of-page-action :allow)
   (interactor :interactor :height 170))
  (:layouts
   (default (vertically () (horizontally () table summary) interactor))
   (table-only (vertically () table interactor)))
  (:default-initargs :pretty-name "Ledger" :entries (sample-entries)))

(defun visible-entries (frame)
  (entries-below (filter frame) (entries frame)))

;;; Accounts are strings. The type completes over the accounts in use and takes a new name.

(define-presentation-type account ())

(define-presentation-method presentation-typep (object (type account))
  (stringp object))

(define-presentation-method present (object (type account) stream (view textual-view) &key)
  (write-string object stream))

(define-presentation-method accept ((type account) stream (view textual-view) &key)
  (multiple-value-bind (object success string)
      (completing-from-suggestions (stream :partial-completers '(#\:) :allow-any-input t)
        (dolist (name (account-names (entries *application-frame*)))
          (suggest name name)))
    (declare (ignore success))
    (let ((name (or object string)))
      (when (or (null name) (string= name ""))
        (simple-parse-error "An account needs a name"))
      name)))

;;; An entry is named by its date, account and amount wherever it is not a row of the table.

(define-presentation-method present (entry (type entry) stream (view textual-view) &key)
  (format stream "~A ~A ~,2F" (entry-date entry) (entry-account entry) (entry-amount entry)))

;;; The table, redisplayed row by row

(defun display-table (frame pane)
  (let ((entries (visible-entries frame)))
    (updating-output (pane :unique-id 'heading :cache-value (filter frame) :cache-test #'string=)
      (with-text-face (pane :bold)
        (if (string= (filter frame) "")
            (write-line "All accounts" pane)
            (format pane "Account ~A~%" (filter frame)))))
    (formatting-table (pane :x-spacing 18)
      (formatting-row (pane)
        (dolist (heading '("Date" "Account" "Amount" "Note"))
          (formatting-cell (pane)
            (with-text-face (pane :italic) (write-string heading pane)))))
      (dolist (entry entries)
        (updating-output (pane :unique-id entry :id-test #'eq
                               :cache-value (entry-values entry) :cache-test #'equal)
          (with-output-as-presentation (pane entry 'entry :single-box t)
            (formatting-row (pane)
              (formatting-cell (pane) (write-string (entry-date entry) pane))
              (formatting-cell (pane) (present (entry-account entry) 'account :stream pane))
              (formatting-cell (pane :align-x :right)
                (with-drawing-options (pane :ink (if (minusp (entry-amount entry)) +red3+ +black+))
                  (format pane "~,2F" (entry-amount entry))))
              (formatting-cell (pane) (write-string (entry-note entry) pane)))))))
    (updating-output (pane :unique-id 'total
                           :cache-value (list (length entries) (total entries)) :cache-test #'equal)
      (format pane "~%~D entr~:@P, total ~,2F~%" (length entries) (total entries)))))

;;; The sums of the accounts as a table with bars, and their structure as a graph

(defun display-summary (frame pane)
  (let* ((entries (entries frame))
         (names (account-names entries))
         (largest (reduce #'max names :key (lambda (name) (abs (total (entries-below name entries))))
                                      :initial-value 1)))
    (with-text-face (pane :bold) (write-line "Sums" pane))
    (formatting-table (pane :x-spacing 14)
      (dolist (name names)
        (let ((sum (total (entries-below name entries))))
          (formatting-row (pane)
            (formatting-cell (pane) (present name 'account :stream pane))
            (formatting-cell (pane :align-x :right) (format pane "~,2F" sum))
            (formatting-cell (pane :align-y :center)
              (draw-rectangle* pane 0 0 (max 1 (* 120 (/ (abs sum) largest))) 9
                               :ink (if (minusp sum) +red3+ +dark-green+)))))))
    (terpri pane)
    (with-text-face (pane :bold) (write-line "Structure" pane))
    (format-graph-from-roots
     (list "")
     (lambda (prefix stream)
       (let ((sum (total (entries-below prefix entries))))
         (if (string= prefix "")
             (format stream "all ~,2F" sum)
             (with-output-as-presentation (stream prefix 'account)
               (format stream "~A ~,2F" (subseq prefix (1+ (or (position #\: prefix :from-end t) -1)))
                       sum)))))
     (lambda (prefix) (account-children prefix entries))
     :stream pane :orientation :horizontal :graph-type :tree
     :duplicate-test #'string= :generation-separation 30)))

;;; Commands

(define-command (com-add-entry :command-table entry-commands :name t :menu t
                               :keystroke (#\n :control))
    ((account 'account :prompt "account")
     (amount 'real :prompt "amount")
     (note 'string :prompt "note" :default "")
     &key (date 'string :default (today) :prompt "date"))
  (let ((frame *application-frame*))
    (setf (entries frame) (append (entries frame) (list (make-entry date account amount note)))
          (changed-p frame) t)))

(define-command (com-edit-entry :command-table entry-commands :name t :menu t)
    ((entry 'entry :prompt "entry" :gesture :select))
  (let ((date (entry-date entry))
        (account (entry-account entry))
        (amount (entry-amount entry))
        (note (entry-note entry))
        (stream *query-io*))
    (accepting-values (stream :own-window t :label "Edit entry")
      (setf date (accept 'string :stream stream :prompt "Date" :default date))
      (terpri stream)
      (setf account (accept 'account :stream stream :prompt "Account" :default account))
      (terpri stream)
      (setf amount (accept 'real :stream stream :prompt "Amount" :default amount))
      (terpri stream)
      (setf note (accept 'string :stream stream :prompt "Note" :default note)))
    (setf (entry-date entry) date
          (entry-account entry) account
          (entry-amount entry) amount
          (entry-note entry) note
          (changed-p *application-frame*) t)))

(define-command (com-delete-entry :command-table entry-commands :name t :menu t)
    ((entry 'entry :prompt "entry" :gesture :delete))
  (let ((frame *application-frame*))
    (setf (entries frame) (remove entry (entries frame))
          (changed-p frame) t)))

(define-command (com-show-account :command-table view-commands :name t :menu t)
    ((account 'account :prompt "account"))
  (setf (filter *application-frame*) account))

(define-presentation-to-command-translator show-this-account
    (account com-show-account view-commands
     :gesture :select
     :documentation "Show only this account"
     :pointer-documentation ((object stream) (format stream "Show only ~A" object)))
    (object)
  (list object))

(define-command (com-show-all :command-table view-commands :name t :menu t
                              :keystroke (#\a :control))
    ()
  (setf (filter *application-frame*) ""))

(define-command (com-change-layout :command-table view-commands :name t :menu t
                                   :keystroke (#\l :control))
    ()
  (let ((frame *application-frame*))
    (setf (frame-current-layout frame)
          (if (eq (frame-current-layout frame) 'default) 'table-only 'default))))

(define-command (com-save :command-table file-commands :name t :menu t
                          :keystroke (#\s :control))
    ((file 'pathname :prompt "file" :default (or (file *application-frame*) #p"ledger.data")))
  (let ((frame *application-frame*))
    (save-entries (entries frame) file)
    (setf (file frame) file
          (changed-p frame) nil)
    (format (get-frame-pane frame 'interactor) "~D entr~:@P written to ~A~%"
            (length (entries frame)) file)))

(define-command (com-load :command-table file-commands :name t :menu t)
    ((file 'pathname :prompt "file" :default (or (file *application-frame*) #p"ledger.data")))
  (let ((frame *application-frame*))
    (setf (entries frame) (load-entries file)
          (file frame) file
          (filter frame) ""
          (changed-p frame) nil)))

(define-command (com-quit :command-table file-commands :name t :menu t
                          :keystroke (#\q :control))
    ()
  (let ((frame *application-frame*))
    (case (if (changed-p frame)
              (menu-choose '(("Quit without saving" :value :quit)
                             ("Save and quit" :value :save)
                             ("Stay" :value :stay))
                           :label "There are changes")
              :quit)
      (:save (com-save (or (file frame) #p"ledger.data"))
       (frame-exit frame))
      (:quit (frame-exit frame)))))

(defun run (&key file)
  (run-frame-top-level
   (if file
       (make-application-frame 'ledger :file file :entries (load-entries file))
       (make-application-frame 'ledger))))
