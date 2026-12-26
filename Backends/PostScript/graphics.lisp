;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2001 by Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) Copyright 2001 by Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) Copyright 2002 by Alexey Dejneka <adejneka@comail.ru>
;;;  (c) Copyright 2002 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;
;;; ---------------------------------------------------------------------------
;;;

;;; TODO:
;;;
;;; - (?) blending
;;; - MEDIUM-DRAW-TEXT*
;;; - - landscape orientation
;;; - - (?) :transform-glyphs
;;; - structure this file

(in-package #:clim-postscript)

;;; Postscript output utilities
(defun write-number (stream number)
  (format stream "~,3F " (coerce number 'single-float)))

(defun write-angle (stream angle)
  (write-number stream (* angle (/ 180 pi))))

(defun write-coordinates (stream x y)
  (write-number stream x)
  (write-number stream y))

(defun write-transformation* (stream mxx mxy myx myy tx ty)
  (write-char #\[ stream)
  (dolist (c (list mxx myx mxy myy tx ty))
     (write-number stream c))
  (write-string "] " stream))

;;; Low level functions
(defstruct postscript-procedure
  (name nil :type (or symbol string))
  (body "" :type string))

(defvar *dictionary-name* "McCLIMDict")

(defvar *procedures* (make-hash-table))

(defvar *extra-entries* 0)

(defun dump-reencode (sink)
  (format sink "
% base-font-name new-font-name encoding-vector ReEncode -->
/ReEncode
{
  5 dict
  begin
    /newencoding exch def
    /newfontname exch def
    /basefontname exch def

    /basefontdict basefontname findfont def
    /newfont basefontdict maxlength dict def

    basefontdict
    {
      exch dup dup /FID ne exch /Encoding ne and
      { exch newfont 3 1 roll put }
      { pop pop }
      ifelse
    } forall

    newfont /FontName newfontname put
    newfont /Encoding newencoding put
    newfontname newfont definefont pop
  end
} def

/R { 2 1 roll 0 rmoveto show } def

/ISOmapping 256 array def
")
  (format sink "ISOmapping~%")
  (dotimes (i 256)
    (format sink "  dup ~3D /~A put~%" i (or (aref *iso-latin-1-symbolic-names* i) ".notdef")))
  (format sink "pop~%~%")

  (dolist (k '("Times-Roman" "Times-Italic" "Times-Bold" "Times-BoldItalic"
               "Helvetica" "Helvetica-Oblique" "Helvetica-Bold" "Helvetica-BoldOblique"
               "Courier" "Courier-Oblique" "Courier-Bold" "Courier-BoldOblique"))
    (format sink "/~A /~A-iso ISOmapping ReEncode~%" k k)))

(defun write-postscript-dictionary (stream)
  ;;; FIXME: DSC
  (format stream "~&%%BeginProlog~%")
  (format stream "/~A ~D dict def ~2:*~A begin~%"
          *dictionary-name* (+ (hash-table-count *procedures*)
                               *extra-entries*))
  (loop for proc being each hash-value in *procedures*
     for name = (postscript-procedure-name proc)
     and body = (postscript-procedure-body proc)
     do (format stream "/~A { ~A } def~%" name body))
  (format stream "end~%")
  (dump-reencode stream)
  (format stream "%%EndProlog~%"))

(defmacro define-postscript-procedure
    ((name &key postscript-name postscript-body
           (extra-entries 0)) args
     &body body)
  (check-type name symbol)
  (check-type postscript-name (or symbol string))
  (check-type postscript-body string)
  (check-type extra-entries unsigned-byte)
  `(progn
     (setf (gethash ',name *procedures*)
           (make-postscript-procedure :name ,postscript-name
                                      :body ,postscript-body))
     (maxf *extra-entries* ,extra-entries)
     (defun ,name ,args ,@body)))

;;;
(define-postscript-procedure
    (moveto* :postscript-name "m"
             :postscript-body "moveto")
    (stream x y)
  (write-coordinates stream x y)
  (format stream "m~%"))

(define-postscript-procedure
    (lineto* :postscript-name "l"
             :postscript-body "lineto")
    (stream x y)
  (write-coordinates stream x y)
  (format stream "l~%"))

(define-postscript-procedure
    (put-rectangle* :postscript-name "pr"
                    :postscript-body
                    "/y2 exch def /x2 exch def /y1 exch def /x1 exch def
x1 y1 moveto x2 y1 lineto x2 y2 lineto x1 y2 lineto closepath"
                    :extra-entries 4)
    (stream x1 y1 x2 y2)
  (write-coordinates stream x1 y1)
  (write-coordinates stream x2 y2)
  (format stream "pr~%"))

(define-postscript-procedure (put-line* :postscript-name "pl"
                                        :postscript-body "moveto lineto")
    (stream x1 y1 x2 y2)
  (write-coordinates stream x2 y2)
  (write-coordinates stream x1 y1)
  (format stream "pl~%"))

(define-postscript-procedure
    (curveto* :postscript-name "c"
              :postscript-body "curveto")
    (stream x1 y1 x2 y2 x3 y3)
  (write-coordinates stream x1 y1)
  (write-coordinates stream x2 y2)
  (write-coordinates stream x3 y3)
  (format stream "c~%"))

(defun put-outline (stream outline closed)
  (trace-outline outline closed
                 (alexandria:curry #'moveto* stream)
                 (alexandria:curry #'lineto* stream)
                 (alexandria:curry #'curveto* stream)
                 (lambda () (format stream "closepath~%"))))

;;;;
;;; Postscript output utilities
(defmacro with-graphics-state ((stream) &body body)
  `(invoke-with-graphics-state ,stream
    (lambda () ,@body)))

(defun postscript-save-graphics-state (stream)
  (when (stream-drawing-p stream)
    (format (sheet-mirror stream) "gsave~%")))

(defun postscript-restore-graphics-state (stream)
  (when (stream-drawing-p stream)
    (format (sheet-mirror stream) "grestore~%")))

(defun invoke-with-graphics-state (stream continuation)
  (postscript-save-graphics-state stream)
  (funcall continuation)
  (postscript-restore-graphics-state stream))

(defun postscript-clip (stream cell)
  (loop for (kind . outlines) in cell
        do (format stream "newpath~%")
           (when (eq kind :outside)
             (put-outline stream *page-outline* t))
           (dolist (outline outlines)
             (put-outline stream outline t))
           (format stream (if (eq kind :nonzero) "clip~%" "eoclip~%"))))

(defmacro with-postscript-drawing ((stream medium &rest kinds) &body body)
  "Evaluate BODY in each part of the clipping region of MEDIUM with the graphics
state KINDS set. STREAM is bound to the stream to write to."
  (alexandria:with-gensyms (cell)
    (alexandria:once-only (medium)
      `(let ((,stream (medium-drawable ,medium)))
         (dolist (,cell (medium-clipping-cells ,medium))
           (with-graphics-state ((medium-sheet ,medium))
             (postscript-clip ,stream ,cell)
             (postscript-actualize-graphics-state ,stream ,medium ,@kinds)
             ,@body))))))

;;; Graphics state

(defgeneric postscript-set-graphics-state (stream medium kind))

(defun postscript-actualize-graphics-state (stream medium &rest kinds)
  "Sets the graphics parameters named in KINDS."
  (dolist (kind kinds)
    (postscript-set-graphics-state stream medium kind)))

;;; Line style
(defconstant +postscript-line-joints+ '(:miter 0
                                        :round 1
                                        :bevel 2
                                        :none 2))

(defconstant +postscript-line-caps+ '(:butt 0
                                      :round 1
                                      :square 2 ; extended butt caps
                                      :no-end-point 0))

(defconstant +normal-line-width+ (/ 2.0 3.0))

(defun transformation-scale (transformation)
  (multiple-value-bind (x y) (transform-distance transformation 1 1)
    (sqrt (/ (+ (expt x 2) (expt y 2)) 2))))

(defun line-style-scale (line-style medium)
  "The length of the unit of LINE-STYLE on the page, which may be scaled to fit."
  (* (transformation-scale (sheet-transformation (medium-sheet medium)))
     (ecase (line-style-unit line-style)
       (:normal +normal-line-width+)
       ((:point :device) 1)
       (:coordinate (transformation-scale (medium-transformation medium))))))

(defmethod line-style-effective-thickness
    (line-style (medium postscript-medium))
  (* (line-style-thickness line-style)
     (line-style-scale line-style medium)))

(defun medium-line-thickness (medium)
  (line-style-effective-thickness (medium-line-style medium) medium))

(defmethod line-style-effective-dashes (line-style (medium postscript-medium))
  (let ((dashes (line-style-dashes line-style))
        (scale (line-style-scale line-style medium)))
    (map 'list (lambda (length) (coerce (* scale length) 'single-float))
         (if (eq dashes t) '(3 3) dashes))))

(defun miter-limit (medium)
  (/ (sin (/ (medium-miter-limit medium) 2))))

(defmethod postscript-set-graphics-state (stream medium
                                          (kind (eql :line-style)))
  (let ((line-style (medium-line-style medium)))
    (write-number stream (line-style-effective-thickness line-style medium))
    (format stream "setlinewidth ~A setlinejoin ~A setlinecap "
            (getf +postscript-line-joints+
                  (line-style-joint-shape line-style))
            (getf +postscript-line-caps+
                  (line-style-cap-shape line-style)))
    (write-number stream (miter-limit medium))
    (format stream "setmiterlimit~%[")
    (dolist (length (line-style-effective-dashes line-style medium))
      (write-number stream length))
    (format stream "] 0 setdash~%")))

;;; Color
(defgeneric medium-color-rgb (medium ink))

(defmethod medium-color-rgb (medium (ink clime:indirect-ink))
  ;; If foreground/background doesn't resolve properly it is a bug in core
  ;; system. We could have masked it with the following code. --jd 2018-09-27
  #+ (or)
  (alexandria:switch (ink)
    (+foreground-ink+ (medium-color-rgb (medium-foreground medium)))
    (+background-ink+ (medium-color-rgb (medium-background medium)))
    (otherwise (medium-color-rgb (clime:indirect-ink-ink ink))))
  (medium-color-rgb medium (clime:indirect-ink-ink ink)))

(defmethod medium-color-rgb (medium (ink color))
  (declare (ignore medium))
  (color-rgb ink))

(defmethod medium-color-rgb (medium ink)
  (warn "~s: unsupported ink ~s." medium ink)
  (values 1.0 0.0 1.0))

(defmethod postscript-set-graphics-state (stream medium (kind (eql :color)))
  (multiple-value-bind (r g b)
      (medium-color-rgb medium (medium-ink medium))
    (write-number stream r)
    (write-number stream g)
    (write-number stream b)
    (format stream "setrgbcolor~%")))

;;; Medium drawing functions

(defun put-points (stream medium coord-seq)
  (let ((tr (medium-device-transformation medium))
        (radius (/ (medium-line-thickness medium) 2)))
    (map-repeated-sequence 'nil 2
                           (lambda (x y)
                             (format stream "newpath~%")
                             (with-transformed-position (tr x y)
                               (write-coordinates stream x y))
                             (write-number stream radius)
                             (format stream "0 360 arc~%")
                             (format stream "fill~%"))
                           coord-seq)))

(defmethod medium-draw-point* ((medium postscript-medium) x y)
  (with-postscript-drawing (stream medium :color)
    (put-points stream medium (list x y))))

(defmethod medium-draw-points* ((medium postscript-medium) coord-seq)
  (with-postscript-drawing (stream medium :color)
    (put-points stream medium coord-seq)))

(defmethod medium-draw-line* ((medium postscript-medium) x1 y1 x2 y2)
  (medium-draw-lines* medium (list x1 y1 x2 y2)))

(defmethod medium-draw-lines* ((medium postscript-medium) coord-seq)
  (let ((tr (medium-device-transformation medium)))
    (with-postscript-drawing (stream medium :line-style :color)
      (format stream "newpath~%")
      (map-repeated-sequence 'nil 4
                             (lambda (x1 y1 x2 y2)
                               (with-transformed-position (tr x1 y1)
                                 (with-transformed-position (tr x2 y2)
                                   (put-line* stream x1 y1 x2 y2))))
                             coord-seq)
      (format stream "stroke~%"))))

(defun draw-outline (medium outline closed filled)
  (let ((outline (transform-outline (medium-device-transformation medium) outline)))
    (with-postscript-drawing (stream medium :line-style :color)
      (format stream "newpath~%")
      (put-outline stream outline closed)
      (format stream (if filled "eofill~%" "stroke~%")))))

(defmethod medium-draw-polygon*
    ((medium postscript-medium) coord-seq closed filled)
  (assert (evenp (length coord-seq)))
  (draw-outline medium (make-outline 2 (coerce coord-seq 'list) nil) closed filled))

(defmethod medium-draw-rectangle*
    ((medium postscript-medium) x1 y1 x2 y2 filled)
  (medium-draw-rectangles* medium (list x1 y1 x2 y2) filled))

(defmethod medium-draw-rectangles*
    ((medium postscript-medium) position-seq filled)
  (assert (evenp (length position-seq)))
  (let ((tr (medium-device-transformation medium)))
    (with-postscript-drawing (stream medium :line-style :color)
      (format stream "newpath~%")
      (map-repeated-sequence 'nil 4
                             (lambda (x1 y1 x2 y2)
                               (multiple-value-call #'put-rectangle* stream
                                 (transform-position tr (min x1 x2) (min y1 y2))
                                 (transform-position tr (max x1 x2) (max y1 y2))))
                             position-seq)
      (format stream (if filled "fill~%" "stroke~%")))))

(defmethod medium-draw-ellipse* ((medium postscript-medium) center-x center-y
                                 radius1-dx radius1-dy radius2-dx radius2-dy
                                 start-angle end-angle filled)
  (let ((outline (ellipse-outline center-x center-y
                                  radius1-dx radius1-dy radius2-dx radius2-dy
                                  start-angle end-angle filled)))
    (when outline
      (draw-outline medium outline
                    (<= (* 2 pi) (abs (- end-angle start-angle)))
                    filled))))

(defun medium-font (medium)
  (text-style-mapping (port medium) (medium-merged-text-style medium)))

(defun %font-name-postscript-name (font-name)
  (etypecase font-name
    (clim-postscript-font:postscript-device-font-name
     (let ((font-info (clim-postscript-font:get-font-info font-name)))
       (unless font-info
         (error "Unknown font: ~S" font-info))
       (clim-postscript-font:font-info-name font-info)))
    (clim-postscript-font:postscript-font-name
     (concatenate 'string (clim-postscript-font:font-name-name font-name) "-iso"))))

(defmethod postscript-set-graphics-state (stream medium
                                          (kind (eql :text-style)))
  (let* ((font-name (medium-font medium))
         (font (%font-name-postscript-name font-name))
         (size (clim-postscript-font:font-name-size font-name)))
    (pushnew font (slot-value (medium-sheet medium) 'document-fonts)
             :test #'string=)
    (format stream "/~A findfont ~D scalefont setfont~%"
            font
            size))) ;### evil hack.

(defun postscript-escape-char (char)
  (case char
    (#\Linefeed "\\n")
    (#\Return "\\r")
    (#\Tab "\\t")
    (#\Backspace "\\b")
    (#\Page "\\f")
    (#\\ "\\\\")
    (#\( "\\(")
    (#\) "\\)")
    (t (if (standard-char-p char)
           (string char)
           (format nil "\\~3,'0O" (char-code char))))))

(defun postscript-escape-string (string)
  (apply #'concatenate 'string
         (map 'list #'postscript-escape-char string)))

(defmethod climi::medium-line-direction (medium)
  (declare (ignore medium))
  :left-to-right)
(defmethod climi::medium-page-direction (medium)
  (declare (ignore medium))
  :top-to-bottom)

(defmethod medium-draw-text* ((medium postscript-medium) string x y
                              start end
                              align-x align-y
                              toward-x toward-y transform-glyphs)
  (setf string (representable-string medium (subseq (string string) start end)
                                     (medium-font medium)))
  (with-postscript-drawing (file-stream medium :color :text-style)
    (multiple-value-bind (total-width total-height final-x final-y baseline)
        (let* ((font-name (medium-font medium))
               (font (clim-postscript-font:font-name-metrics-key font-name))
               (size (clim-postscript-font:font-name-size font-name)))
          (clim-postscript-font:text-size-in-font font size string 0 nil))
      (declare (ignore final-x final-y))
      (multiple-value-bind (mxx mxy myx myy tx ty)
          (climi::get-transformation
           (compose-transformations
            (medium-native-transformation medium)
            (draw-text-transformation* medium x y toward-x toward-y transform-glyphs)))
        (format file-stream "[~,3F ~,3F ~,3F ~,3F ~,3F ~,3F] concat~%"
                mxx mxy myx myy tx ty))
      (let ((x (ecase align-x
                 (:baseline 0)
                 (:left 0)
                 (:center (- (/ total-width 2)))
                 (:right (- total-width))))
            (y (ecase align-y
                 (:baseline 0)
                 (:top baseline)
                 (:center (- (- (/ total-height 2) baseline)))
                 (:bottom (- (- total-height baseline))))))
        (moveto* file-stream x y)
        (format file-stream "[~,3F ~,3F ~,3F ~,3F ~,3F ~,3F] concat~%"
                1 0 0 -1 0 0)
        (format file-stream "(~A) show~%"
                (postscript-escape-string string))))))
