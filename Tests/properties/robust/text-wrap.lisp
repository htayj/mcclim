(cl:in-package #:clim-properties)

;;; A text editor that wraps its lines

(define-application-frame wrap-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'editor-counted-pane :ncolumns 6 :nlines 4 :value ""
                                                  :end-of-line-action :wrap*)))
  (:layouts (default (vertically (:width 110 :height 160)
                       (scrolling (:scroll-bars :vertical) editor)))))

(defvar *told-row-counts* '())

(defun wrap-note-row-count (gadget count)
  (push count *told-row-counts*)
  (wrap-set-height gadget count))

(defun wrap-set-height (gadget count)
  (let ((height (* (min count 8) (text-style-height (medium-text-style gadget) gadget))))
    (change-space-requirements (climi::pane-scroller gadget)
                               :height height :min-height height :max-height height)))

(define-application-frame wrap-height-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'editor-counted-pane
                             :ncolumns 6 :nlines 1 :value ""
                             :end-of-line-action :wrap*
                             :row-count-changed-callback 'wrap-note-row-count))
          (rest (make-pane 'label-pane :label "rest")))
  (:layouts (default (vertically (:width 110 :height 400)
                       (scrolling (:scroll-bars nil) editor)
                       (+fill+ rest)))))

(define-generator gen-wrap-text () #'stringp
  (map (lambda (words) (format nil "~{~A~}" words))
       (list (gen-member "a" "of " "gjpqy" "  " " " "words " "awordwiderthantheview" "ÅÊ "
                         (string #\Tab) (string #\Newline))
             :max-length 30)))

(define-generator gen-wrap-width () #'integerp (gen-integer-in 60 260))

(defun wrap-resize (pane width)
  (let ((frame (pane-frame pane)))
    (layout-frame frame width (bounding-rectangle-height (frame-top-level-sheet frame)))))

(defun wrap-call-with-text (text width function)
  (editor-call-with-pane
   0
   (lambda (pane window)
     (declare (ignore window))
     (wrap-resize pane width)
     (setf (gadget-value pane) text)
     (funcall function pane))
   'wrap-frame))

(defun wrap-rows (pane)
  "A list of (line start end) for each row of PANE."
  (let ((rows '()))
    (climi::map-over-rows (lambda (line number start end line-number)
                            (holds (= line-number (cluffer:line-number line)))
                            (holds (= number (length rows)))
                            (push (list line start end) rows))
                          pane)
    (reverse rows)))

(defproperty input.gadget.rows-are-the-text
    ((text (gen-wrap-text)) (width (gen-wrap-width)) (new-width (gen-wrap-width)))
    (:suite :mcclim.properties.input :cost :heavy)
  (wrap-call-with-text
   text width
   (lambda (pane)
     (wrap-rows pane)
     (wrap-resize pane new-width)
     (let* ((rows (wrap-rows pane))
            (row-width (climi::editor-row-width pane))
            (parts (loop for (line start end) in rows
                         collect (subseq (climi::shown-line-string line) start end))))
       (classify (if (> (length rows) (1+ (count #\Newline text))) :wrapped :not-wrapped))
       (holds (string= text (gadget-value pane)))
       (holds (= (length rows) (clime:gadget-row-count pane)))
       (holds (string= (remove #\Newline text) (format nil "~{~A~}" parts)))
       (loop for ((line start end) next) on rows
             for part in parts
             for shown = (string-right-trim '(#\Space #\Tab) part)
             do (holds (or (<= (text-size pane shown) row-width) (= (length shown) 1))
                       "~S is wider than ~D" part row-width)
                (when (and next (eq line (first next)))
                  (holds (< start end))
                  (holds (or (find (char part (1- (length part))) '(#\Space #\Tab))
                             (not (find #\Space part)))
                         "~S ends inside a word that fits in a row" part)))))))

(defproperty input.gadget.a-place-in-rows-is-found-again
    ((text (gen-wrap-text)) (width (gen-wrap-width)))
    (:suite :mcclim.properties.input :cost :heavy)
  (wrap-call-with-text
   text width
   (lambda (pane)
     (let ((cursor (climi::edit-cursor pane))
           (half (/ (text-style-height (medium-text-style pane) pane) 2)))
       (loop for (line start end) in (wrap-rows pane)
             for number from 0
             do (loop for position from start to end
                      when (climi::position-in-row-p line position start end)
                        do (climi::smooth-set-position cursor line position)
                           (multiple-value-bind (x y whole-x)
                               (climi::editor-cursor-place pane cursor)
                             (holds (= y (* number 2 half)))
                             (when (= x whole-x)
                               (multiple-value-bind (found-line found)
                                   (climi::edward-cursor-position-from-coordinates
                                    pane x (+ y half))
                                 (holds (and (eq line found-line) (= position found))
                                        "~D in row ~D is found as ~D"
                                        position number found))))))))))

(defun wrap-cursor (pane)
  (let ((cursor (climi::edit-cursor pane)))
    (list (cluffer:line-number cursor) (cluffer:cursor-position cursor))))

(defproperty input.gadget.down-and-up-return-to-the-column
    ((text (gen-wrap-text)) (width (gen-wrap-width))
     (right (gen-integer-in 0 12)) (down (gen-integer-in 1 6)))
    (:suite :mcclim.properties.input :cost :heavy)
  (wrap-call-with-text
   text width
   (lambda (pane)
     (handle-event pane (input-command-event pane :bob))
     (loop repeat right do (handle-event pane (input-command-event pane :forward)))
     (multiple-value-bind (x y whole-x)
         (climi::editor-cursor-place pane (climi::edit-cursor pane))
       (declare (ignore y))
       (let* ((place (wrap-cursor pane))
              (row (climi::cursor-row pane (climi::edit-cursor pane)))
              (down (min down (- (clime:gadget-row-count pane) row 1))))
         (if (and (= x whole-x) (plusp down))
             (progn
               (classify :moved)
               (loop repeat down do (handle-event pane (input-command-event pane :next-line)))
               (holds (= (+ row down) (climi::cursor-row pane (climi::edit-cursor pane))))
               (loop repeat down do (handle-event pane (input-command-event pane :previous-line)))
               (holds (equal place (wrap-cursor pane))))
             (classify :no-room)))))))

(define-generator gen-wrap-operation () #'consp
  (frequency
   (8 (gen-editor-operation))
   (3 (tuple :text (gen-wrap-text)))
   (2 (tuple :width (gen-wrap-width)))
   (2 (tuple :objects (gen-input-pieces)))
   (1 (tuple :style (gen-member :tiny :normal :huge)))))

(defun wrap-yank-objects (pane pieces)
  "Yank what PIECES describe, among it objects that an input editor can hold. The gadget takes
their text."
  (let ((items (coerce (alexandria:mappend #'input-piece-items pieces) 'vector)))
    (when (plusp (length items))
      (climi::edward-kill-object pane items nil)
      (handle-event pane (input-command-event pane :yank))))
  (climi::map-over-lines (lambda (line)
                           (holds (every #'characterp (cluffer:items line))))
                         (climi::editor-buffer pane)))

(defun wrap-perform (pane window operation)
  (destructuring-bind (kind argument &rest more) operation
    (declare (ignore more))
    (case kind
      (:text (setf (gadget-value pane) argument))
      (:width (wrap-resize pane argument))
      (:objects (wrap-yank-objects pane argument))
      (:style (setf (pane-text-style pane) (make-text-style :sans-serif :roman argument)))
      (t (editor-perform pane window operation)))))

(defproperty repaint.wrapped-text-equals-repaint
    ((text (gen-wrap-text))
     (operations (list (gen-wrap-operation) :min-length 1 :max-length 10)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (let ((climi::*kill-ring* (make-instance 'climi::kill-ring-history)))
    (editor-call-with-pane
     0
     (lambda (pane window)
       (setf (gadget-value pane) text)
       (dolist (operation operations)
         (wrap-perform pane window operation)
         (robust-check-differences window (robust-repaint-differences window))))
     'wrap-frame)))

(define-regression repaint.wrapped-text-equals-repaint.with-objects
    repaint.wrapped-text-equals-repaint
  "words of words" ((:objects ((:small 3) (:text 2) (:box 8) (:small 1))) (:drag 5 5 90 40)))

(define-planted-defect input.gadget.keeps-objects-in-its-lines
    (:suite :mcclim.properties.repaint
     :method (climi::ie-yank-kill-ring (climi::text-editing-gadget cluffer:buffer t t)))
  (lambda (gadget buffer event numarg)
    (declare (ignore buffer event numarg))
    (climi::find-slide gadget :yank (climi::edit-cursor gadget))
    (climi::insert-gadget-text gadget (climi::edward-yank-kill gadget))))

(defun wrap-check-cursor-is-seen (pane)
  (climi::place-edit-cursor pane)
  (let* ((top (nth-value 1 (climi::cursor-position (climi::edit-cursor pane))))
         (bottom (+ top (text-style-height (medium-text-style pane) pane))))
    (with-bounding-rectangle* (nil y1 nil y2) (climi::pane-viewport-region pane)
      ;; The height of a row is not a whole number, and its sums are rounded.
      (holds (<= (- y1 1/100) top bottom (+ y2 1/100))
             "the cursor from ~D to ~D is not in the view from ~D to ~D" top bottom y1 y2))))

(defproperty input.gadget.a-program-sets-the-height-to-the-rows
    ((text (gen-wrap-text))
     (operations (list (frequency
                        (6 (tuple :type (gen-member #\a #\b #\Space)))
                        (6 (tuple :command (gen-member :newline :erase :kill-line :eob :bob
                                                       :next-line :yank :clear)))
                        (3 (tuple :text (gen-wrap-text)))
                        (3 (tuple :width (gen-wrap-width)))
                        (2 (tuple :objects (gen-input-pieces)))
                        (2 (tuple :style (gen-member :tiny :normal :huge))))
                       :min-length 1 :max-length 10)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((climi::*kill-ring* (make-instance 'climi::kill-ring-history))
        (*told-row-counts* '()))
    (editor-call-with-pane
     0
     (lambda (pane window)
       (wrap-set-height pane (clime:gadget-row-count pane))
       (dolist (operation (cons (list :text text) operations))
         (let ((told (length *told-row-counts*))
               (before (clime:gadget-row-count pane)))
           (wrap-perform pane window operation)
           ;; A program that changes the height of the rows sets the height for the same number.
           (when (eq (first operation) :style)
             (wrap-set-height pane (clime:gadget-row-count pane)))
           (robust-repaint-differences window)
           (let ((rows (clime:gadget-row-count pane))
                 (calls (- (length *told-row-counts*) told)))
             (classify (cond ((= rows before) :same) ((> rows 8) :scrolled) (t :other-number)))
             (holds (= rows (if *told-row-counts* (first *told-row-counts*) 1)))
             (holds (<= calls (if (= rows before) 0 1))
                    "~D calls for ~S from ~D to ~D rows" calls operation before rows)
             (holds (= (bounding-rectangle-height (climi::pane-viewport-region pane))
                       (* (min rows 8) (text-style-height (medium-text-style pane) pane))))
             (unless (eq (first operation) :text)
               (wrap-check-cursor-is-seen pane))))))
     'wrap-height-frame)))

(define-regression input.gadget.rows-are-the-text.pin
    input.gadget.rows-are-the-text
  "words of words awordwiderthantheview a  " 90 90)

(define-regression input.gadget.rows-are-the-text.new-width
    input.gadget.rows-are-the-text
  "words of words awordwiderthantheview a  " 200 90)

(define-regression input.gadget.a-place-in-rows-is-found-again.pin
    input.gadget.a-place-in-rows-is-found-again
  "words of words awordwiderthantheview a  " 90)

(define-regression input.gadget.down-and-up-return-to-the-column.pin
    input.gadget.down-and-up-return-to-the-column
  "words of words a gjpqy words of words" 90 4 2)

(define-regression input.gadget.down-and-up-return-to-the-column.behind-the-end-of-a-row
    input.gadget.down-and-up-return-to-the-column
  "awordwiderthantheviewof gjpqy" 89 10 1)

(define-regression input.gadget.a-program-sets-the-height-to-the-rows.of-another-text-style
    input.gadget.a-program-sets-the-height-to-the-rows
  "words of words" ((:style :huge) (:type #\a) (:style :tiny) (:width 70)))

(define-regression repaint.wrapped-text-equals-repaint.pin
    repaint.wrapped-text-equals-repaint
  "words of words a gjpqy words of words"
  ((:command :bob) (:type #\a) (:type #\Space) (:drag 5 10 60 40) (:command :eob)
   (:compose "gjy") (:compose "") (:width 200) (:command :erase)))

(define-regression input.gadget.a-program-sets-the-height-to-the-rows.pin
    input.gadget.a-program-sets-the-height-to-the-rows
  "words of words" ((:type #\a) (:command :newline) (:width 70) (:width 250) (:command :clear)))

(define-planted-defect input.gadget.rows-break-inside-words
    (:suite :mcclim.properties.input :function climi::row-end)
  (lambda (string start row-width advance)
    (max (1+ start)
         (or (loop for end from (length string) above start
                   when (<= (funcall advance start end) row-width) return end)
             0))))

(define-planted-defect input.gadget.rows-keep-the-old-width
    (:suite :mcclim.properties.input :function climi::line-rows)
  (let ((kept (make-hash-table :test #'eq)))
    (lambda (editor line measures)
      (let ((rows (call-original editor line measures))
            (count (cluffer:item-count line)))
        (if (eql count (car (gethash line kept)))
            (cdr (gethash line kept))
            (cdr (setf (gethash line kept) (cons count rows))))))))

(define-planted-defect input.gadget.moves-over-lines-not-rows
    (:suite :mcclim.properties.input :function climi::move-cursor-over-rows)
  (lambda (editor count)
    (climi::smooth-move-line (climi::editor-buffer editor) (climi::edit-cursor editor) count)))

(define-planted-defect input.gadget.tells-the-rows-only-after-a-key
    (:suite :mcclim.properties.input :method (climi::note-view-laid-out
                                              (climi::text-editing-gadget t)))
  (lambda (gadget new-size-p)
    (declare (ignore gadget new-size-p))
    nil))

(define-planted-defect repaint.wrapped-text-is-not-painted-for-a-new-row
    (:suite :mcclim.properties.repaint :function climi::row-look)
  (lambda (gadget line line-number start end selection pre-edit)
    (declare (ignore start end))
    (call-original gadget line line-number 0 0 selection pre-edit)))

(define-planted-defect input.gadget.a-place-behind-a-row-is-in-the-next-one
    (:suite :mcclim.properties.input :function climi::position-in-row)
  (lambda (editor line start end x)
    (let ((place (call-original editor line start end x)))
      (if (= place (1- end)) end place))))

(defproperty input.gadget.the-wheel-leaves-the-cursor-and-a-key-shows-it
    ((rows (gen-integer-in 9 30)) (steps (gen-integer-in 1 20)) (key (gen-member #\a #\Space)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((*told-row-counts* '()))
    (editor-call-with-pane
     0
     (lambda (pane window)
       (declare (ignore window))
       (setf (gadget-value pane) (format nil "~{~A~^~%~}" (make-list rows :initial-element "a")))
       (handle-event pane (input-command-event pane :eob))
       (wrap-check-cursor-is-seen pane)
       (let ((place (wrap-cursor pane))
             (top (bounding-rectangle-min-y (climi::pane-viewport-region pane))))
         (loop repeat steps do (turn-wheel pane -1))
         (holds (< (bounding-rectangle-min-y (climi::pane-viewport-region pane)) top))
         (holds (equal place (wrap-cursor pane)))
         (handle-event pane (input-character-event pane key))
         (wrap-check-cursor-is-seen pane)))
     'wrap-height-frame)))

(define-regression input.gadget.the-wheel-leaves-the-cursor-and-a-key-shows-it.pin
    input.gadget.the-wheel-leaves-the-cursor-and-a-key-shows-it
  30 20 #\a)

(defproperty input.gadget.pre-edited-text-counts-in-the-rows
    ((words (gen-integer-in 1 12)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((*told-row-counts* '()))
    (editor-call-with-pane
     0
     (lambda (pane window)
       (declare (ignore window))
       (editor-compose pane (format nil "~{~A~^ ~}" (make-list words :initial-element "gjpqy")))
       (let ((rows (clime:gadget-row-count pane)))
         (classify (if (= rows 1) :one-row :more-rows))
         (holds (equal (if (= rows 1) '() (list rows)) *told-row-counts*))
         (editor-compose pane "")
         (holds (= 1 (clime:gadget-row-count pane)))
         (holds (equal (if (= rows 1) '() (list 1 rows)) *told-row-counts*))))
     'wrap-height-frame)))

(define-regression input.gadget.pre-edited-text-counts-in-the-rows.pin
    input.gadget.pre-edited-text-counts-in-the-rows
  12)

(define-regression input.gadget.a-program-sets-the-height-to-the-rows.above-the-limit
    input.gadget.a-program-sets-the-height-to-the-rows
  #.(format nil "~{~A~}" (make-list 30 :initial-element "words "))
  ((:command :eob) (:width 200) (:width 70)))

(define-planted-defect input.gadget.a-new-height-leaves-the-cursor-behind
    (:suite :mcclim.properties.input :function climi::show-edit-cursor)
  (constantly nil))

;;; A program can take the gadget away when it is told the number of rows

(defvar *wrap-way-to-go* :hide)

(defun wrap-take-away (gadget count)
  (push count *told-row-counts*)
  (ecase *wrap-way-to-go*
    (:hide (setf (frame-current-layout (pane-frame gadget)) 'hidden))
    (:disown (sheet-disown-child (sheet-parent gadget) gadget))))

(define-application-frame wrap-leaving-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'editor-counted-pane
                             :ncolumns 6 :nlines 4 :value ""
                             :end-of-line-action :wrap*
                             :row-count-changed-callback 'wrap-take-away))
          (other (make-pane 'label-pane :label "other")))
  (:layouts (default (vertically (:width 110 :height 160) editor))
            (hidden (vertically (:width 110 :height 160) other))))

(defproperty input.gadget.the-number-of-rows-can-take-the-gadget-away
    ((change (gen-member :key :compose :value)) (way (gen-member :hide :disown)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((*told-row-counts* '()) (*wrap-way-to-go* way))
    (editor-call-with-pane
     0
     (lambda (pane window)
       (ecase change
         (:key (handle-event pane (input-command-event pane :newline)))
         (:compose (editor-compose pane "gjpqy gjpqy gjpqy gjpqy"))
         (:value (setf (gadget-value pane) (format nil "a~%b"))))
       (holds (= 1 (length *told-row-counts*)))
       (holds (not (sheet-grafted-p pane)))
       (when (eq way :hide)
         (robust-check-differences window (robust-repaint-differences window))
         (setf (frame-current-layout (pane-frame pane)) 'default)
         (holds (= (clime:gadget-row-count pane) (first *told-row-counts*)))
         (robust-check-differences window (robust-repaint-differences window))))
     'wrap-leaving-frame)))

(define-regression input.gadget.the-number-of-rows-can-take-the-gadget-away.by-a-key
    input.gadget.the-number-of-rows-can-take-the-gadget-away
  :key :disown)

(define-regression input.gadget.the-number-of-rows-can-take-the-gadget-away.by-a-value
    input.gadget.the-number-of-rows-can-take-the-gadget-away
  :value :hide)

(define-planted-defect input.gadget.goes-on-without-a-window
    (:suite :mcclim.properties.input :function climi::update-gadget)
  (lambda (gadget)
    (climi::ask-for-text-space gadget)
    (climi::place-edit-cursor gadget)
    (climi::repaint-changed-rows gadget)
    (climi::scroll-extent* gadget (climi::edit-cursor gadget))))

(define-planted-defect input.gadget.tells-the-rows-twice
    (:suite :mcclim.properties.input :function climi::tell-row-count)
  (lambda (gadget)
    (let ((told (climi::told-row-count gadget)))
      (call-original gadget)
      (unless (= told (climi::told-row-count gadget))
        (clime:row-count-changed-callback gadget (gadget-client gadget) (gadget-id gadget)
                                          (climi::told-row-count gadget))))))
