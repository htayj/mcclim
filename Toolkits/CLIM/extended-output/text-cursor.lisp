;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2001 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

;;; Standard-Text-Cursor class
(defclass standard-text-cursor (cursor)
  ((sheet :initarg :sheet :accessor cursor-sheet)
   (x :initarg :x-position :accessor cursor-position-x)
   (y :initarg :y-position :accessor cursor-position-y)
   (dx :initarg :x-offset :accessor cursor-offset-x)
   (dy :initarg :y-offset :accessor cursor-offset-y)
   (ex :initarg :x-extent :accessor cursor-extent-x)
   (ey :initarg :y-extent :accessor cursor-extent-y)
   (line-size :initform 0 :accessor cursor-line-size
              :documentation "What the next line break passes at least.")
   (used-line :initform nil :accessor cursor-used-line
              :documentation "The place of a line that has text from before the current indentation.")
   (line-texts :initform '() :accessor cursor-line-texts
               :documentation "NIL, or a baseline followed by the text records whose last line is
the current line, latest first. None of them is above that baseline.")
   (first-baseline :initform nil :accessor cursor-first-baseline
                   :documentation "The baseline of the first line that has ended, or NIL.")
   (placed-p :initform nil :accessor cursor-placed-p
             :documentation "Whether something else than recorded text has put the cursor in its place.")
   ;; XXX what does "cursor is active" mean?
   ;; It means that the sheet (stream) updates the cursor, though currently the
   ;; cursor appears to be always updated after stream text operations. -- moore
   (cursor-active :reader cursor-active)
   (cursor-state  :reader cursor-state)
   (ink :initform nil
        :documentation "The ink of all drawings of the cursor, or NIL before the first one.")))

(macrolet ((def (name)
             `(defmethod (setf ,name) (new (cursor standard-text-cursor))
                (let ((old (slot-value cursor ',name)))
                  (setf (slot-value cursor ',name) new)
                  (unless (eql old new)
                    (note-cursor-change cursor ',name old new))
                  new))))
  (def cursor-active)
  (def cursor-state))

(defun decode-cursor-visibility (visibility)
  (ecase visibility
    ((:on t) (values t t))
    (:off    (values t nil))
    ((nil)   (values nil nil))))

(defmethod equals ((a standard-text-cursor) (b standard-text-cursor))
  (and (coordinate= (slot-value a 'x) (slot-value b 'x))
       (coordinate= (slot-value a 'y) (slot-value b 'y))
       (coordinate= (cursor-offset-x a) (cursor-offset-x b))
       (coordinate= (cursor-offset-y a) (cursor-offset-y b))
       (coordinate= (cursor-extent-x a) (cursor-extent-x b))
       (coordinate= (cursor-extent-y a) (cursor-extent-y b))))

(defmethod initialize-instance :after
    ((object standard-text-cursor) &key (visibility :on))
  (with-slots (cursor-active cursor-state) object
    (setf (values cursor-active cursor-state) (decode-cursor-visibility visibility)))
  (setf (cursor-position object) (values 0 0))
  (setf (cursor-offset object) (values 0 0))
  (setf (cursor-extent object) (values 0 0)))

(defmethod print-object ((cursor standard-text-cursor) stream)
  (with-slots (x y) cursor
    (print-unreadable-object (cursor stream :type t)
      (format stream "~D ~D ~A" x y (cursor-visibility cursor)))))

(defmethod cursor-focus ((cursor standard-text-cursor))
  (when-let* ((sheet (cursor-sheet cursor))
              (port (port sheet)))
    (and (eq sheet (port-keyboard-input-focus port))
         (not (port-keyboard-away-p port)))))

(defmethod (setf cursor-focus) (focusp (cursor standard-text-cursor))
  "Give the keyboard to the sheet of CURSOR, or take it away so that no sheet in the window
has it."
  (when-let* ((sheet (cursor-sheet cursor))
              (port (port sheet)))
    (cond ((eq (and focusp t) (eq sheet (port-keyboard-input-focus port))))
          (focusp
           (setf (port-keyboard-input-focus port) sheet))
          (t
           (focus-sheet port (get-top-level-sheet sheet)))))
  focusp)

(defmethod cursor-visibility ((cursor standard-text-cursor))
  (if (cursor-active cursor)
      (if (cursor-state cursor)
          :on
          :off)
      nil))

(defmethod (setf cursor-visibility) (nv (cursor standard-text-cursor))
  (multiple-value-bind (active state) (decode-cursor-visibility nv)
    (setf (cursor-state cursor)  state
          (cursor-active cursor) active)))

(defmethod cursor-position ((cursor standard-text-cursor))
  (with-slots (x y) cursor
    (values x y)))

(defmethod* (setf cursor-position) (nx ny (cursor standard-text-cursor))
  (with-slots (x y) cursor
    (setf (values x y) (values (or nx x) (or ny y)))))

(defmethod cursor-set-position ((cursor standard-text-cursor) x y &optional fastp)
  (declare (ignore fastp))
  (setf (cursor-position cursor) (values x y)))

(defmethod cursor-offset ((cursor standard-text-cursor))
  (with-slots (dx dy) cursor
    (values dx dy)))

(defmethod* (setf cursor-offset) (nx ny (cursor standard-text-cursor))
  (with-slots (dx dy) cursor
    (setf (values dx dy) (values (or nx dx) (or ny dy)))))

(defmethod cursor-extent ((cursor standard-text-cursor))
  (with-slots (ex ey) cursor
    (values ex ey)))

(defmethod* (setf cursor-extent) (nx ny (cursor standard-text-cursor))
  (with-slots (ex ey) cursor
    (setf (values ex ey) (values (or nx ex) (or ny ey)))))

(defun cursor-width (cursor)
  (abs (+ (cursor-offset-x cursor) (cursor-extent-x cursor))))

(defun cursor-height (cursor)
  (abs (+ (cursor-offset-y cursor) (cursor-extent-y cursor))))

(defun cursor-size (cursor)
  (values (cursor-width cursor) (cursor-height cursor)))

(defun update-cursor (target source)
  (setf (cursor-position target) (cursor-position source)
        (cursor-offset target) (cursor-offset source)
        (cursor-extent target) (cursor-extent source)
        (cursor-line-size target) (cursor-line-size source))
  target)

(defun increment-cursor-position (cursor dx dy)
  (let ((dx (or dx 0))
        (dy (or dy 0)))
    (multiple-value-bind (x y) (cursor-position cursor)
      (setf (cursor-position cursor)
            (values (+ x dx) (+ y dy))))))

;;; This macro is used to ensure that the cursor is restored to its old state
;;; after the operation. -- jd 2024-01-05
(defmacro with-cursor-off ((cursor) &body body)
  (alexandria:once-only (cursor)
    `(letf ((#1=(cursor-visibility ,cursor) #1#)
            (#2=(cursor-position ,cursor)   #2#)
            (#3=(cursor-offset ,cursor)     #3#)
            (#4=(cursor-extent ,cursor)     #4#)
            (#5=(cursor-line-size ,cursor)  #5#)
            (#6=(cursor-line-texts ,cursor) #6#)
            (#7=(cursor-first-baseline ,cursor) #7#))
       ,@body)))

(defmethod bounding-rectangle* ((cursor standard-text-cursor))
  (with-slots (x y dx dy ex ey) cursor
    (values x y
            (+ x dx ex) (+ y dy ey))))

(defclass cursor-ink (indirect-ink everywhere-mixin)
  ((cursor :initarg :cursor :reader cursor-ink-cursor))
  (:default-initargs :symbol nil :default nil)
  (:documentation "The present color of a cursor, for output that is drawn again later."))

(defmethod indirect-ink-ink ((ink cursor-ink))
  (if (cursor-focus (cursor-ink-cursor ink)) +red+ +blue+))

(defun ink-of-cursor (cursor)
  "The same ink for each drawing of CURSOR, so that redisplay finds an unchanged record equal."
  (with-slots (ink) cursor
    (or ink (setf ink (make-instance 'cursor-ink :cursor cursor)))))

(defmethod draw-design (sheet (cursor standard-text-cursor) &rest args)
  (when (eq (cursor-visibility cursor) :on)
    (with-bounding-rectangle* (x1 y1 x2 y2) cursor
      (let ((ink (ink-of-cursor cursor)))
        (cond
          ((and (= x1 x2) (= y1 y2))
           (apply #'draw-point* sheet x1 y1
                  (append args (list :line-thickness 8 :ink ink))))
          ((or (= x1 x2) (= y1 y2))
           (apply #'draw-line* sheet x1 y1 x2 y2
                  (append args (list :line-thickness 2 :ink ink))))
          (t
           (apply #'draw-rectangle* sheet x1 y1 x2 y2
                  (append args (list :filled nil :ink ink)))))))))
