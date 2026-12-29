;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2002 by Alexey Dejneka <adejneka@comail.ru>
;;;
;;; ---------------------------------------------------------------------------
;;;

;;; TODO:
;;;
;;; - Kerning, ligatures.
;;; - device fonts

(in-package #:clim-postscript-font)

(defclass postscript-font-medium (basic-medium)
  ((reported :initform (list) :accessor reported)))

(defclass postscript-font-port (basic-port) ())

(defclass font-info ()
  ((name :type string :initarg :name :reader font-info-name)
   (ascent :initarg :ascent :reader font-info-ascent)
   (descent :initarg :descent :reader font-info-descent)
   (italic-angle :initarg :italic-angle :reader font-info-italic-angle)
   (char-names :initform (make-array 256 :initial-element nil)
               :reader font-info-char-names)
   (char-infos :initform (make-hash-table :test 'equal)
               :reader font-info-char-infos)))

(defclass char-metrics ()
  ((width :initarg :width :reader char-width)
   (ascent :initarg :ascent :reader char-ascent)
   (descent :initarg :descent :reader char-descent)
   (xmin :initarg :xmin :reader char-xmin)
   (xmax :initarg :xmax :reader char-xmax)))

(defvar *font-metrics* (make-hash-table :test 'equal))

(defclass postscript-font-name ()
  ((name :initarg :name :reader font-name-name)
   (size :initarg :size :reader font-name-size)
   (substitute-p :initarg :substitute-p :initform nil :reader font-name-substitute-p)))

;;; FIXME postscript-device-font-name is not tested anywhere! Add regression
;;; tests in Examples module. -- jd 2018-11-07
(defclass postscript-device-font-name (postscript-font-name)
  ((font-file :initarg :font-file :reader postscript-device-font-name-font-file)
   (metrics-file :initarg :metrics-file :reader postscript-device-font-name-metrics-file)))

(defun get-font-info (font-name)
  (gethash font-name *font-metrics*))

(defun font-name-metrics-key (font-name)
  (etypecase font-name
    (postscript-device-font-name font-name)
    (postscript-font-name (font-name-name font-name))))

(defun define-font-metrics (name ascent descent angle char-infos &optional (font-name nil))
  (let ((font-info (make-instance 'font-info
                                  :name name
                                  :ascent ascent
                                  :descent descent
                                  :italic-angle angle)))
    (setf (gethash (or font-name name) *font-metrics*) font-info)
    (loop for (code name width ascent descent xmin xmax) in char-infos
         do (when (>= code 0)
              (setf (aref (font-info-char-names font-info) code)
                    name))
         (setf (gethash name (font-info-char-infos font-info))
               (make-instance 'char-metrics
                              :width width
                              :ascent ascent
                              :descent descent
                              :xmin xmin
                              :xmax xmax)))))

(defun report-once (medium key control &rest arguments)
  "Warn about KEY the first time that it occurs in the document of MEDIUM."
  (unless (member key (reported medium))
    (push key (reported medium))
    (apply #'warn control arguments)))

(defun find-character-metrics (char font-info)
  (let ((code (char-code char)))
    (when (< code 256)
      (values (gethash (aref *iso-latin-1-symbolic-names* code)
                       (font-info-char-infos font-info))))))

(defgeneric foreign-character-metrics (medium font-info char)
  (:documentation "The metrics of CHAR in another font that MEDIUM uses when the
font FONT-INFO has no glyph for it, or NIL.")
  (:method (medium font-info char)
    (declare (ignore medium font-info char))
    nil))

(defvar *no-metrics*
  (make-instance 'char-metrics :width 0 :ascent 0 :descent 0 :xmin 0 :xmax 0))

(defun character-metrics (char font-info medium)
  "The metrics of CHAR, or of the question mark that is drawn instead of it. A font of
symbols may have neither."
  (or (find-character-metrics char font-info)
      (foreign-character-metrics medium font-info char)
      (find-character-metrics #\? font-info)
      *no-metrics*))

(defun representable-string (medium string font-name)
  "STRING with question marks for the characters that the font has no glyph for."
  (let ((font-info (get-font-info (font-name-metrics-key font-name))))
    (flet ((missing-p (char)
             (not (or (find-character-metrics char font-info)
                      (foreign-character-metrics medium font-info char)))))
      (alexandria:if-let ((char (find-if #'missing-p string)))
        (progn
          (report-once medium :glyph
                       "The font ~A has no glyph for ~S; the document shows ? for such characters."
                       (font-info-name font-info) char)
          (substitute-if #\? #'missing-p string))
        string))))

;;; FIXME this function assumes LTR direction.
(defun text-size-in-font (font-name size string start end &optional medium)
  (declare (string string))
  (unless end (setq end (length string)))
  (let* ((scale (/ size 1000))
         (font-info (or (gethash font-name *font-metrics*)
                        (error "Unknown font ~S." font-name)))
         ;; Vertical metrics.
         (ascent (font-info-ascent font-info))
         (descent (font-info-descent font-info))
         (line-height (+ ascent descent))
         (upper-height 0)
         ;; Horizontal metrics.
         (width 0)
         (upper-width 0))
    (loop for i from start below end
          for char = (aref string i)
          do (cond ((char= char #\Newline)
                    (maxf upper-width width)
                    (incf upper-height line-height)
                    (setf width 0))
                   (t (incf width (char-width (character-metrics char font-info medium))))))
    (let* ((total-w (max upper-width width))
           (total-h (+ upper-height line-height))
           (final-x width)
           (final-y (if (and (plusp end)
                             (char= (aref string (1- end)) #\newline))
                        total-h
                        upper-height))
           (baseline (+ upper-height ascent)))
      (values (* scale total-w)
              (* scale total-h)
              (* scale final-x)
              (* scale final-y)
              (* scale baseline)))))

;;;
(defconstant +postscript-fonts+
  '(:fix ((:roman . "Courier")
          (:bold . "Courier-Bold")
          (:italic . "Courier-Oblique")
          ((:bold :italic) . "Courier-BoldOblique"))
    :serif ((:roman . "Times-Roman")
            (:bold . "Times-Bold")
            (:italic . "Times-Italic")
            ((:bold :italic) . "Times-BoldItalic"))
    :sans-serif ((:roman . "Helvetica")
                 (:bold . "Helvetica-Bold")
                 (:italic . "Helvetica-Oblique")
                 ((:bold :italic) . "Helvetica-BoldOblique"))))

(defun find-postscript-font (family face)
  (cdr (assoc face (getf +postscript-fonts+ family) :test #'equal)))

(defmethod text-style-mapping ((port postscript-font-port)
                               (text-style text-style)
                               &optional character-set window)
  (declare (ignore character-set window))
  (multiple-value-bind (family face size) (text-style-components text-style)
    (let* ((family (or family :fix))
           (face (or face :roman))
           (found (find-postscript-font family face))
           (name (or found
                     (find-postscript-font family :roman)
                     (find-postscript-font :fix face)
                     (find-postscript-font :fix :roman))))
      (unless found
        (warn "There is no PostScript font for ~S. ~A is used." text-style name))
      (make-instance 'postscript-font-name :name name :size (climb:normalize-font-size size)
                                           :substitute-p (not found)))))

(defmethod text-style-mapping-exists-p :around
    ((port postscript-font-port) text-style &optional character-set exact-size-required)
  (declare (ignore character-set exact-size-required))
  (handler-case (and (call-next-method)
                     (not (font-name-substitute-p (text-style-mapping port text-style))))
    (warning () nil)))

(defmethod (setf text-style-mapping)
    (mapping (port postscript-font-port) (text-style text-style)
     &optional character-set window)
  (declare (ignore character-set window))
  (when (not (gethash mapping *font-metrics*))
       (cerror "Ignore." "Mapping text style ~S to an unknown font ~S."
               text-style mapping))
  (climi::set-shared-entry (port-text-style-mappings port) text-style mapping))

;; The following four functions should be rewritten: AFM contains all
;; needed information
(defmethod text-style-ascent (text-style (medium postscript-font-medium))
  (let* ((font-name (text-style-mapping (port medium)
                                        (merge-text-styles text-style
                                                           (medium-merged-text-style medium))))
         (font-info (or (gethash (font-name-metrics-key font-name)
                                 *font-metrics*)
                        (error "Unknown font ~S." font-name)))
         (size (font-name-size font-name)))
    (* (/ size 1000) (font-info-ascent font-info))))


(defmethod text-style-descent (text-style (medium postscript-font-medium))
  (let* ((font-name (text-style-mapping (port medium)
                                        (merge-text-styles text-style
                                                           (medium-merged-text-style medium))))
         (font-info (or (gethash (font-name-metrics-key font-name)
                                 *font-metrics*)
                        (error "Unknown font ~S." font-name)))
         (size (font-name-size font-name)))
    (* (/ size 1000) (font-info-descent font-info))))

(defmethod text-style-height (text-style (medium postscript-font-medium))
  (multiple-value-bind (width height final-x final-y baseline)
      (text-size medium "Iq" :text-style text-style)
    (declare (ignore width final-x final-y baseline))
    height))

(defmethod text-style-width (text-style (medium postscript-font-medium))
  (multiple-value-bind (width height final-x final-y baseline)
      (text-size medium "M" :text-style text-style)
    (declare (ignore height final-x final-y baseline))
    width))

(defmethod climb:text-bounding-rectangle*
    ((medium postscript-font-medium) string &key text-style (start 0) end)
  (setf string (string string))
  (climi::orf end (length string))
  (when (>= start end)
    (return-from climb:text-bounding-rectangle*
      (values 0 0 0 0 0 0)))
  (setf text-style
        (if text-style
            (merge-text-styles text-style
                               (medium-merged-text-style medium))
            (medium-merged-text-style medium)))
  (let* ((font-name (text-style-mapping (port medium) text-style))
         (metrics-key (font-name-metrics-key font-name))
         (size (font-name-size font-name))
         (scale (float (/ size 1000))))
    (multiple-value-bind (width ymin ymax xmin xmax
                          font-ascent font-descent
                          direction first-not-done)
        (psfont-text-extents metrics-key string :start start :end end :medium medium)
      (declare (ignore direction first-not-done))
      (multiple-value-bind (cursor-dx cursor-dy)
          (ecase (climb:medium-line-direction medium)
            ((:left-to-right :right-to-left)
             (values width 0))
            ((:top-to-bottom :bottom-to-top)
             (values 0 (+ font-ascent font-descent))))
        (values (* scale (min 0 xmin)) (* scale (min (- font-ascent) ymin))
                (* scale (max width xmax)) (* scale (max font-descent ymax))
                (* scale cursor-dx) (* scale cursor-dy))))))

(defun psfont-text-extents (metrics-key string &key (start 0) (end (length string)) medium)
  (let ((font-info (or (gethash metrics-key *font-metrics*)
                       (error "Unknown font ~S." metrics-key))))
    (flet ((metrics (index)
             (character-metrics (char string index) font-info medium)))
      (let* ((width (loop for i from start below end
                          sum (char-width (metrics i))))
             (last (metrics (1- end))))
        (values
         width
         (loop for i from start below end
               minimize (- (char-ascent (metrics i))))
         (loop for i from start below end
               maximize (char-descent (metrics i)))
         (char-xmin (metrics start))
         (- width (- (char-width last) (char-xmax last)))
         (font-info-ascent font-info)
         (font-info-descent font-info)
         0 end)))))

(defmethod text-size ((medium postscript-font-medium) string
                      &key text-style (start 0) end)
  (when (characterp string) (setq string (string string)))
  (climi::orf end (length string))
  (let* ((font-name (text-style-mapping (port medium)
                                        (merge-text-styles text-style
                                                           (medium-merged-text-style medium))))
         (size (font-name-size font-name))
         (metrics-key (font-name-metrics-key font-name)))
    (text-size-in-font metrics-key size string start end medium)))

(defmethod make-device-font-text-style ((port postscript-font-port) font-name)
  (check-type font-name postscript-device-font-name)
  (let ((text-style (make-instance 'clim-internals::device-font-text-style
                                   :display-device port
                                   :device-font-name font-name)))
    (multiple-value-bind (dict-name ascent descent angle char-infos)
        (with-open-file (stream (postscript-device-font-name-metrics-file font-name)
                                :direction :input
                                :external-format :latin-1)
          (read-afm-stream stream))
      (define-font-metrics dict-name ascent descent angle char-infos font-name))
    (setf (text-style-mapping port text-style) font-name)
    text-style))
