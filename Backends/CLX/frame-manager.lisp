;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000,2001 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2004 Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2014 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2016-2018 Elias Mårtenson <lokedhs@gmail.com>
;;;  (c) copyright 2016-2019 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The frame manager and ad-hoc sheet class generation logic of the
;;; CLX backend.
;;;

(in-package #:clim-clx)

;;; CLX-FRAME-MANAGER class

(defclass clx-frame-manager (standard-frame-manager)
  ((mirroring :initarg :mirroring
              :initform :single
              :reader mirroring)
   (class-gensym :initarg :class-gensym
                 :initform (gensym "CLX-")
                 :reader class-gensym)))

(defmethod climb:make-frame-manager ((port clx-basic-port))
  (apply #'make-instance 'clx-frame-manager :port port
         (cdr (port-server-path port))))

;;; We use &ALLOW-OTHER-KEYS since the INITIALIZE-INSTANCE for
;;; CLX-PORT passes various initargs that CLX-FRAME-MANAGER doesn't
;;; necessarily accept.
(defmethod initialize-instance :after ((instance clx-frame-manager)
                                       &key &allow-other-keys))

;; Abstract pane lookup logic

(defmethod find-concrete-pane-class ((fm clx-frame-manager)
                                     pane-type &optional errorp)
  ;; This backend doesn't have any specialized pane implementations
  ;; but depending on circumstances it may add optional mirroring to
  ;; the class by defining an ad-hoc subclass. Such automatically
  ;; defined concrete classes use a name that is interned in the
  ;; backend package and derived from the original class name by
  ;; including a gensym prefix, the original symbol package and the
  ;; original symbol name.
  (declare (ignore pane-type errorp))
  (maybe-add-mirroring-superclasses
   (call-next-method) (mirroring fm)
   (symbol-name (class-gensym fm)) (find-package '#:clim-clx)
   (lambda (concrete-pane-class)
     `(,(find-class 'mirrored-sheet-mixin)
       ,@(unless (subtypep concrete-pane-class 'sheet-with-medium-mixin)
           `(,(find-class 'permanent-medium-sheet-output-mixin)))
       ,concrete-pane-class))))

;;; Default mirroring predicate
(defun add-mirroring-superclasses-p (class mirroring)
  (cond ((functionp mirroring)
         (funcall mirroring class))
        ((subtypep class 'mirrored-sheet-mixin)
         nil)
        ((and (eq mirroring :single)
              (subtypep class 'top-level-sheet-pane))
         t)
        ((and (eq mirroring :full)
              (subtypep class 'basic-pane))
         t)
        ((and (eq mirroring :random) ; for testing
              (or (subtypep class 'top-level-sheet-pane)
                  (zerop (random 2)))))))

;;; This is an example of how MAKE-PANE-1 might create specialized
;;; instances of the generic pane types based upon the type of the
;;; frame manager. However, in the CLX case, we don't expect there to
;;; be any CLX specific panes. CLX uses the default generic panes
;;; instead.
(defun maybe-add-mirroring-superclasses
    (concrete-pane-class mirroring
     class-name-prefix class-name-package compute-superclasses)
  (flet ((make-class-name (concrete-class-name)
           (intern (climi::string-concat
                    class-name-prefix
                    "-"
                    (if-let ((package (symbol-package
                                       concrete-class-name)))
                      (package-name package)
                      "UNINTERNED")
                    ":"
                    concrete-class-name)
                   class-name-package))
         (define-class (metaclass name concrete-class)
           (let* ((superclasses (funcall compute-superclasses concrete-class))
                  (class (make-instance metaclass
                                        :name name
                                        :direct-superclasses superclasses)))
             (setf (find-class name) class))))
    (if (add-mirroring-superclasses-p concrete-pane-class mirroring)
        (multiple-value-bind (concrete-class concrete-class-name)
            (if (typep concrete-pane-class 'class)
                (values concrete-pane-class (class-name concrete-pane-class))
                (values (find-class concrete-pane-class) concrete-pane-class))
          (multiple-value-bind (class-symbol foundp)
              (make-class-name concrete-class-name)
            (if foundp
                (find-class class-symbol)
                (define-class (class-of concrete-class)
                              class-symbol
                              concrete-class))))
        concrete-pane-class)))

(defmethod adopt-frame :after ((fm clx-frame-manager) (frame menu-frame))
  (when (sheet-enabled-p (slot-value frame 'top-level-sheet))
    (xlib:map-window
     (window (sheet-direct-mirror (slot-value frame 'top-level-sheet))))))

(defun tell-window-manager-about-space-requirements
    (pane &optional width height old-width old-height)
  "Give the window manager the limits of PANE for WIDTH and HEIGHT, by default the size that
the frame asks for. They include the old size, if there is one, because a window manager may
force the window into the new limits before it hears of the new size."
  (unless (typep pane 'top-level-sheet-pane)
    (return-from tell-window-manager-about-space-requirements nil))
  (multiple-value-bind (w h x y) (climi::frame-geometry* (pane-frame pane))
    (let ((width (or width w))
          (height (or height h))
          (window (window (sheet-direct-mirror pane))))
      (multiple-value-bind (min-width min-height max-width max-height)
          (climi::window-size-limits pane width height)
        (setf (xlib:wm-normal-hints window)
              (xlib:make-wm-size-hints
               :user-specified-position-p (and x y)
               :x (and x (round-coordinate x)) :y (and y (round-coordinate y))
               :width (round width) :height (round height)
               :min-width (round (min min-width (or old-width min-width)))
               :min-height (round (min min-height (or old-height min-height)))
               :max-width (round (max max-width (or old-width max-width)))
               :max-height (round (max max-height (or old-height max-height)))))))))

(defmethod note-size-limits-changed ((port clx-basic-port) (sheet top-level-sheet-pane))
  (with-bounding-rectangle* (:width width :height height) sheet
    (tell-window-manager-about-space-requirements sheet width height)
    (xlib:display-force-output (clx-port-display port))))

(defmethod adopt-frame :after
    ((fm clx-frame-manager) (frame standard-application-frame))
  (let ((sheet (slot-value frame 'top-level-sheet)))
    (let* ((top-level-sheet (frame-top-level-sheet frame))
           (mirror (sheet-direct-mirror top-level-sheet))
           (window (window mirror)))
      (case (or (clime:find-frame-type frame)
                (and (frame-calling-frame frame) :dialog))
        (:override-redirect (setf (xlib:window-override-redirect window) :on))
        (:dialog (set-window-type window :_NET_WM_WINDOW_TYPE_DIALOG))
        ;; XXX undocumented, experimental, backend-specific.
        (:dock (set-window-type window :_NET_WM_WINDOW_TYPE_DOCK)))
      ;; Set the size limits based on space requirements.
      (tell-window-manager-about-space-requirements top-level-sheet)
      ;; Care for calling-frame, be careful not to trip on missing bits
      (when-let* ((calling-frame (frame-calling-frame frame))
                  (tls (frame-top-level-sheet calling-frame))
                  (calling-mirror (and (eq (port tls) (port fm)) (sheet-mirror tls))))
        (setf (xlib:transient-for window) (window calling-mirror)))
      ;;
      (when (sheet-enabled-p sheet)
        (xlib:map-window window)))))
