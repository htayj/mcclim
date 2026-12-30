(in-package #:clim-internals)

;;;; Part V: Extended Stream Output Facilities

;; CLIM Specification says that E-O-S is a subclass of OUTPUT-STREAM,
;; but it does not say what is it. We infer it is a base class for
;; all CLIM output streams (output-recording-stream included).
(defclass output-stream (fundamental-character-output-stream) ())

;;; 15.2 Extended Output Streams
(define-protocol-class extended-output-stream
    (output-stream)
  ())

;;; :foreground :background :text-style :vertical-spacing :text-margin
;;; :end-of-line-action :end-of-page-action :default-view

;;; 15.3 The Text Cursor
(define-protocol-class cursor ())

;;; 15.3.1 Text Cursor Protocol [complete]

;; cursor [protocol class]
;; cursorp object [protocol predicate]
;; :sheet [Initarg for cursor]
;; standard-text-cursor [class]
(defgeneric cursor-sheet (cursor))
(define-accessor cursor-focus (focusp cursor))
(define-accessor cursor-position (x y cursor))
(defgeneric cursor-set-position (cursor x y &optional fastp)
  (:documentation "The setter of CURSOR-POSITION as a function. The cursor is drawn
with the next output, so that FASTP, which asks not to draw it, has no effect."))
(define-accessor cursor-active (value cursor))
(define-accessor cursor-state (value cursor))
(define-accessor cursor-visibility (value cursor))
(defgeneric note-cursor-change (cursor type old new)
  (:documentation "Called after the part of CURSOR that TYPE names, one of
CURSOR-ACTIVE, CURSOR-STATE and CURSOR-FOCUS, has changed from OLD to NEW.")
  (:method (cursor type old new)
    (declare (ignore cursor type old new))
    nil))

;;; Extra:
(define-accessor cursor-offset (offset-x offset-y cursor))
(define-accessor cursor-extent (extent-x extent-y cursor))

;;; 15.3.2 Stream Text Cursor Protocol [complete]

(define-accessor stream-text-cursor (cursor stream))
(define-accessor stream-cursor-position (x y stream))

;; This is actually in 19.3.1 in CLIM 2.2
(defgeneric stream-set-cursor-position (stream x y))
(defgeneric stream-increment-cursor-position (stream dx dy))

;;; 15.4 Text Protocol [complete]

(defgeneric stream-character-width (stream character &rest text-style)
  (:documentation "The text style is given after the character or as the
keyword argument :TEXT-STYLE."))
(define-keyword-generic stream-string-width (stream character &key start end text-style))
(define-keyword-generic stream-string-output-size (stream string &key start end text-style)
  (:documentation "Five values: the x position after the last character, the
width of the widest line, the y position of the last line, the height of all
lines and the baseline.")
  (:method (stream string &rest args &key start end text-style)
    (declare (ignore start end text-style))
    (multiple-value-bind (width height final-x final-y baseline)
        (apply #'text-size stream string args)
      (values final-x width final-y height baseline))))
(define-accessor stream-text-margin (margin stream))
(defgeneric stream-line-height (stream &rest text-style)
  (:documentation "The text style is given after the stream or as the keyword
argument :TEXT-STYLE."))
(defgeneric stream-line-width (stream)
  (:documentation "McCLIM extension which returns a space between left and right margin for text output."))

;;; McCLIM extends these protocols to allow for multidirectional pages.
(define-accessor stream-baseline (baseline stream))
(define-accessor stream-vertical-spacing (value stream))
(define-accessor stream-horizontal-spacing (value stream))

(defgeneric stream-text-style (stream)
  (:documentation "McCLIM extension returning a default text style of the stream."))


;;; 15.4.1 Mixing Text and Graphics [complete]

(declmacro with-room-for-graphics
  ((&optional stream &key first-quadrant width height move-cursor record-type) &body body))

(declfun invoke-with-room-for-graphics
  (cont stream &key first-quadrant width height move-cursor record-type))

;;; Extra

(defgeneric output-record-offset (record))

;;; 15.4.2 Wrapping of Text Lines [complete]

(define-accessor stream-end-of-line-action (action stream))
(pledge :macro  with-end-of-line-action (stream action) &body body)
(define-accessor stream-end-of-page-action (action stream))
(pledge :macro with-end-of-page-action (stream action) &body body)

;;; McCLIM extensions.
(define-accessor stream-line-direction (direction stream))
(define-accessor stream-page-direction (direction stream))

;;; 16.2 Output Records
(define-protocol-class output-record (bounding-rectangle)
  ())

(define-protocol-class displayed-output-record (output-record)
  ())

;;; McCLIM extension.
(define-protocol-class formatted-output-record (output-record)
  ())

;;; 16.2.1. The Basic Output Record Protocol
(define-accessor output-record-position (x y record))
(define-accessor output-record-start-cursor-position (x y record))
(define-accessor output-record-end-cursor-position (x y record))

(defgeneric output-record-set-position (record x y)
  (:method (record x y)
    (setf (output-record-position record) (values x y))))
(defgeneric output-record-set-start-cursor-position (record x y)
  (:method (record x y)
    (setf (output-record-start-cursor-position record) (values x y))))
(defgeneric output-record-set-end-cursor-position (record x y)
  (:method (record x y)
    (setf (output-record-end-cursor-position record) (values x y))))

(declfun scroll-bar/update-display (scroll-bar))
(declfun convert-from-relative-to-absolute-coordinates (stream record))
(declfun convert-from-absolute-to-relative-coordinates (stream record))
(declfun convert-from-ancestor-to-descendant-coordinates (ancestor descendant))
(declfun convert-from-descendant-to-ancestor-coordinates (descendant ancestor))

;;; The setter is McCLIM extension.
(define-accessor output-record-parent (new-value record))

;;; McCLIM extension.
(defgeneric format-output-record (record stream)
  (:method ((record formatted-output-record) stream)
    (declare (ignore stream))
    record)
  (:documentation "Arranges RECORD children in a class-specific way."))

(defgeneric replay-output-record (record stream &optional region x-offset y-offset))

(defgeneric output-record-hit-detection-rectangle* (record))
(defgeneric output-record-refined-position-test (record x y))
(defgeneric highlight-output-record (record stream state))
(define-accessor displayed-output-record-ink (ink displayed-output-record))

;;; 16.2.2. Output Record "Database" Protocol

(defgeneric output-record-children (record))

(defgeneric add-output-record (child record)
  (:documentation "Sets RECORD to be the parent of CHILD."))

(defgeneric delete-output-record (child record &optional errorp)
  (:documentation "If CHILD is a child of RECORD, sets the parent of
CHILD to NIL."))

(defgeneric clear-output-record (record)
  (:documentation "Sets the parent of all children of RECORD to NIL."))

(defgeneric output-record-count (record))

(defgeneric map-over-output-records-containing-position
  (function record x y &optional x-offset y-offset &rest function-args)
  (:documentation "Maps over all of the children of RECORD that
contain the point at (X,Y), calling FUNCTION on each one. FUNCTION is
a function of one or more arguments, the first argument being the
record containing the point. FUNCTION is also called with all of
FUNCTION-ARGS as APPLY arguments.

If there are multiple records that contain the point,
MAP-OVER-OUTPUT-RECORDS-CONTAINING-POSITION hits the most recently
inserted record first and the least recently inserted record
last. Otherwise, the order in which the records are traversed is
unspecified."))

(defgeneric map-over-output-records-overlapping-region
  (function record region &optional x-offset y-offset &rest function-args)
  (:documentation "Maps over all of the children of the RECORD that
overlap the REGION, calling FUNCTION on each one. FUNCTION is a
function of one or more arguments, the first argument being the record
overlapping the region. FUNCTION is also called with all of
FUNCTION-ARGS as APPLY arguments.

If there are multiple records that overlap the region and that overlap
each other, MAP-OVER-OUTPUT-RECORDS-OVERLAPPING-REGION hits the least
recently inserted record first and the most recently inserted record
last. Otherwise, the order in which the records are traversed is
unspecified. "))

;;; 16.2.2. Output Record "Database" Protocol (extras)
;;;
;;; From the Franz CLIM user's guide but not in the spec... clearly
;;; necessary.

(defgeneric map-over-output-records-1 (continuation record continuation-args))

(defun map-over-output-records
    (function record &optional (x-offset 0) (y-offset 0) &rest function-args)
  "Call FUNCTION on each of the children of RECORD.
FUNCTION is a function of one or more arguments and called with all of
FUNCTION-ARGS as APPLY arguments."
  (declare (ignore x-offset y-offset))
  (map-over-output-records-1 function record function-args))

;;; These two aren't in the spec, but are needed to make indirect
;;; adding/deleting of GADGET-OUTPUT-RECORDs work:

(defgeneric note-output-record-lost-sheet (record sheet))
(defgeneric note-output-record-got-sheet  (record sheet))


;;; 16.2.3. Output Record Change Notification Protocol

(defgeneric recompute-extent-for-new-child (record child))

(defgeneric recompute-extent-for-changed-child
  (record child old-min-x old-min-y old-max-x old-max-y))

(defgeneric tree-recompute-extent (record))

;;; 16.3.2 Graphics Displayed Output Records
(define-protocol-class graphics-displayed-output-record
    (displayed-output-record)
  ())

;;; 16.3.3 Text Displayed Output Record
(define-protocol-class text-displayed-output-record (displayed-output-record)
  ())

;;; 16.3.3 Text Displayed Output Record

(defgeneric add-character-output-to-text-record
  (text-record character text-style width height baseline))

(defgeneric add-string-output-to-text-record
  (text-record string start end text-style width height baseline))

(defgeneric text-displayed-output-record-string (text-record))

;;; 16.4 Output Recording Streams
(define-protocol-class output-recording-stream (output-stream)
  ())

;;; 16.4.1. The Output Recording Stream Protocol

(define-accessor stream-recording-p (value stream))
(define-accessor stream-drawing-p (value stream))
(define-accessor stream-output-history (history stream))
(define-accessor stream-current-output-record (record stream))
(defgeneric stream-clear-output-history (stream))
(defgeneric stream-add-output-record (stream record))
(defgeneric stream-replay (stream &optional region))
(defgeneric erase-output-record (record stream &optional errorp x-offset y-offset)
  (:documentation "RECORD is a record or a list of records. The offsets are added
to the position of the erased area."))

;;; 16.4.3. Text Output Recording
(defgeneric stream-text-output-record (stream &optional text-style)
  (:documentation "Without TEXT-STYLE returns the open text output record or NIL.
Otherwise opens a record when there is none."))
(defgeneric stream-close-text-output-record (stream &optional wrapped)
  (:documentation "WRAPPED tells that the text continues on the next line; see
TEXT-OUTPUT-RECORD-WRAPPED-P."))
(defgeneric stream-add-character-output
  (stream character text-style width height baseline))
(defgeneric stream-add-string-output
  (stream string start end text-style width height baseline))

;;; 16.4.4 Output Recording Utilities [complete]

;; with-output-recording-options (stream &key record draw) &body body [Macro]
(defgeneric invoke-with-output-recording-options
    (stream continuation record draw))

;;; with-new-output-record (stream &optional record-type record &rest initargs) &body body [Macro]
(defgeneric invoke-with-new-output-record
    (stream continuation record-type &rest initargs &key parent &allow-other-keys))

;;; with-output-to-output-record (stream &optional record-type record &rest initargs)) &body body [Macro]
(defgeneric invoke-with-output-to-output-record
    (stream continuation record-type &rest initargs))

(defgeneric make-design-from-output-record (record))

;;; 17.3.1 Table Formatting Protocol
(define-protocol-class table-output-record (formatted-output-record))

;;; 17.3.2 Row and Column Formatting Protocol
(define-protocol-class row-output-record (output-record))
(define-protocol-class column-output-record (output-record))

;;; 17.3.3 Cell Formatting Protocol
(define-protocol-class cell-output-record (output-record))

;;; 17.3.4 Item List Formatting Protocol
(define-protocol-class item-list-output-record (formatted-output-record)
  ())

;;;; 17.3 The Table and Item List Formatting Protocols

(defgeneric map-over-table-elements (function table-record type)
  (:documentation "Applies FUNCTION to all the rows or columns of
TABLE-RECORD that are of type TYPE. TYPE is one of :ROW, :COLUMN or
:ROW-OR-COLUMN. FUNCTION is a function of one argument. The function
skips intervening non-table output record structures."))

(defgeneric map-over-block-cells (function block)
  (:documentation "Applies the FUNCTION to all cells in the BLOCK."))

(defgeneric map-over-row-cells (function row-record)
  (:documentation "Applies FUNCTION to all the cells in the row
ROW-RECORD, skipping intervening non-table output record structures.
FUNCTION is a function of one argument, an output record corresponding
to a table cell within the row."))

(defgeneric map-over-column-cells (function column-record)
  (:documentation "Applies FUNCTION to all the cells in the column
COLUMN-RECORD, skipping intervening non-table output record
structures. FUNCTION is a function of one argument, an output record
corresponding to a table cell within the column."))

(defgeneric map-over-item-list-cells (function item-list-record))

(defgeneric adjust-table-cells (table-record stream))
(defgeneric adjust-multiple-columns
    (table-record stream &optional n-columns x-spacing))
(defgeneric adjust-item-list-cells (item-list-record stream))

;;; 18.2 The Graph Formatting Protocol
(define-protocol-class graph-output-record (formatted-output-record))
(define-protocol-class graph-node-output-record (output-record))

;;; 21.3 Incremental Redisplay Protocol
(define-protocol-class updating-output-record (output-record))

;;;; 21.2
(define-keyword-generic invoke-updating-output
    (stream continuation record-type unique-id id-test cache-value cache-test
     &key fixed-position all-new parent-cache))

(declfun redisplay (record stream &key (check-overlapping t)))

(defgeneric redisplay-output-record
    (record stream &optional check-overlapping x y parent-x parent-y))

;;; 21.3 Incremental Redisplay Protocol.

(defgeneric output-record-unique-id (record))
(defgeneric output-record-cache-value (record))
(defgeneric output-record-fixed-position (record))
(defgeneric output-record-displayer (record))
(defgeneric compute-new-output-records (record stream))
(defgeneric compute-difference-set
    (record &optional check-overlapping
              offset-x offset-y old-offset-x old-offset-y))
(defgeneric augment-draw-set
    (record erases moves draws erase-overlapping move-overlapping
     &optional x-offset y-offset old-x-offset old-y-offset))
(defgeneric note-output-record-child-changed
    (record child mode old-position old-bounding-rectangle stream
     &optional erases moves draws erase-overlapping move-overlapping))

(defgeneric propagate-output-record-changes-p
    (record child mode &optional old-position old-bounding-rectangle))

(defgeneric propagate-output-record-changes
    (record child mode
     &optional old-position old-bounding-rectangle
               erases moves draws erase-overlapping move-overlapping))

(defgeneric match-output-records (record &rest args))

;;; The following operators are stubs and need work. -- jd 2025-03-04

(define-keyword-generic find-child-output-record
    (record use-old-elements record-type
     &key unique-id unique-id-test))
(defgeneric output-record-contents-ok (record))
(defgeneric recompute-contents-ok (record))
(defgeneric cache-output-record (record child unique-id &optional id-test))
(defgeneric decache-child-output-record (record child use-old-elements))
(defgeneric find-cached-output-record
    (record use-old-elements record-type
     &key unique-id unique-id-test &allow-other-keys ))

;;; 21.4 Incremental Redisplay Stream Protocol
(defgeneric redisplayable-stream-p (stream)
  (:method (stream)
    (declare (ignore stream))
    nil))

(defgeneric stream-redisplaying-p (stream)
  (:method (stream)
    (declare (ignore stream))
    nil))

(defgeneric incremental-redisplay
    (stream position erases moves draws erase-overlapping move-overlapping))

;;; 23.6 Views
(define-protocol-class view ())
(defgeneric stream-default-view (stream))
