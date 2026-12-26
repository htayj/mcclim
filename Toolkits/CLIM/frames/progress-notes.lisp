;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Progress notes, as in CLIM 2 on Genera.
;;;

(in-package #:clim-internals)

(defvar *current-progress-note*)

(defclass progress-note ()
  ((name :initarg :name :accessor progress-note-name)
   (stream :initarg :stream :reader progress-note-stream)
   (frame :initarg :frame :reader progress-note-frame)
   (numerator :initform 0 :accessor progress-note-numerator)
   (denominator :initform 1 :accessor progress-note-denominator)
   (displayed :initform nil :accessor progress-note-displayed)))

(defgeneric frame-manager-display-progress-note (frame-manager note))
(defgeneric frame-manager-clear-progress-note (frame-manager note))

(defun make-progress-note (name stream)
  (let ((frame *application-frame*))
    (make-instance 'progress-note
                   :name name
                   :frame frame
                   :stream (or stream (frame-pointer-documentation-output frame)))))

(defun progress-note-fraction (note)
  (with-accessors ((numerator progress-note-numerator)
                   (denominator progress-note-denominator))
      note
    (if (zerop denominator)
        1
        (clamp (/ numerator denominator) 0 1))))

(defun display-progress-note (note)
  (when-let ((fm (frame-manager (progress-note-frame note))))
    (frame-manager-display-progress-note fm note)))

(defun clear-progress-note (note)
  (when-let ((fm (frame-manager (progress-note-frame note))))
    (frame-manager-clear-progress-note fm note)))

(defmethod (setf progress-note-name) :after (name (note progress-note))
  (declare (ignore name))
  (display-progress-note note))

(defun note-progress (numerator &optional (denominator 1) (note *current-progress-note*))
  (when (and (typep numerator 'ratio) (eql denominator 1))
    (setf denominator (denominator numerator)
          numerator (numerator numerator)))
  (setf (progress-note-numerator note) numerator
        (progress-note-denominator note) denominator)
  (display-progress-note note)
  nil)

(defun note-progress-in-phases (numerator
                                &optional (denominator 1) (phase-number 1) (n-phases 1)
                                  (note *current-progress-note*))
  (note-progress (+ (* (1- phase-number) denominator) numerator)
                 (* denominator n-phases)
                 note))

(defmacro noting-progress
    ((stream name &optional (note-var '*current-progress-note*)) &body body)
  `(let ((,note-var (make-progress-note ,name ,stream)))
     (unwind-protect
          (progn
            (display-progress-note ,note-var)
            ,@body)
       (clear-progress-note ,note-var))))

(defmacro dolist-noting-progress
    ((var listform name &optional stream (note-var '*current-progress-note*))
     &body body)
  (with-gensyms (list count total)
    `(let* ((,list ,listform)
            (,total (length ,list))
            (,count 0))
       (noting-progress (,stream ,name ,note-var)
         (dolist (,var ,list)
           (multiple-value-prog1 (locally ,@body)
             (note-progress (incf ,count) ,total ,note-var)))))))

(defmacro dotimes-noting-progress
    ((var countform name &optional stream (note-var '*current-progress-note*))
     &body body)
  (with-gensyms (total)
    `(let ((,total ,countform))
       (noting-progress (,stream ,name ,note-var)
         (dotimes (,var ,total)
           (multiple-value-prog1 (locally ,@body)
             (note-progress (1+ ,var) ,total ,note-var)))))))

(defun clear-progress-note-stream (stream)
  (when (typep stream 'pointer-documentation-pane)
    (setf (pointer-documentation-state stream) nil))
  (window-clear stream))

(defmethod frame-manager-display-progress-note
    ((fm standard-frame-manager) (note progress-note))
  (when-let ((stream (progress-note-stream note)))
    (let* ((name (progress-note-name note))
           (width (bounding-rectangle-width (or (pane-viewport stream) stream)))
           (length (floor (* width (progress-note-fraction note))))
           (display (list name length)))
      (unless (equal display (progress-note-displayed note))
        (setf (progress-note-displayed note) display)
        (clear-progress-note-stream stream)
        (write-string name stream)
        (when (plusp length)
          (let ((top (+ (nth-value 1 (stream-cursor-position stream))
                        (stream-line-height stream))))
            (draw-rectangle* stream 0 top length (+ top 2))))
        (finish-output stream))))
  nil)

(defmethod frame-manager-clear-progress-note
    ((fm standard-frame-manager) (note progress-note))
  (when-let ((stream (progress-note-stream note)))
    (clear-progress-note-stream stream)
    (finish-output stream))
  nil)
