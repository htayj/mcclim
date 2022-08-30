(in-package #:mcclim-sdl2)

;;; Usually ports start with a software renderer, and then evolve towards faster
;;; drawing. A separate base port with null medium saves us from the refactor in
;;; the future, because medium is often tightly coupled with mirror and port.

(defmethod make-medium ((port sdl2-port) sheet)
  (make-instance 'mcclim-null:null-medium :port port :sheet sheet))

;;; SDL2 window on Wayland is not shown until the surface is created. For our
;;; null mirror to be visible, we need to do a minimal amount of "rendering".
;;; On other platforms if we don't do this, we can have a buffer with garbage,
;;; so overall calling this function is beneficial in all cases.
(define-sdl2-request prepare-surface (mirror)
  (let* ((window (sdl2-mirror-window mirror))
         (surface (sdl2:get-window-surface window))
         (width (sdl2:surface-width surface))
         (height (sdl2:surface-height surface))
         (rectangle (sdl2:make-rect 0 0 width height)))
    (sdl2-ffi.functions:sdl-lock-surface surface)
    (unwind-protect
         (sdl2-ffi.functions:sdl-fill-rect surface rectangle #x002828)
      (sdl2-ffi.functions:sdl-unlock-surface surface))
    (sdl2-ffi.functions:sdl-update-window-surface window)))

(defmethod realize-mirror ((port sdl2-port) (sheet unmanaged-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title "(McCLIM)")
           (flags '(:borderless))
           (mirror (sdl2-create-mirror
                    'sdl2-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      mirror)))

(defmethod realize-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title (sheet-pretty-name sheet))
           (flags '(:hidden :resizable))
           (mirror (sdl2-create-mirror
                    'sdl2-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (alx:when-let ((icon (sheet-icon sheet)))
        (let ((resource (ensure-resource (port (alx:ensure-car icon))
                          (sdl2-create-rgb-surface-from-image
                           ^clim-object :synchronize t))))
          (change-window-icon mirror resource)))
      mirror)))

#+ (or) ;; SDL2 port does not implement mirrored sub-windows.
(defmethod realize-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (error "ENOTIMLEMENTED"))

(defmethod destroy-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (destroy-window mirror :synchronize t)
    (deregister-resource port mirror)))

(defmethod set-mirror-geometry
    ((port sdl2-port) (sheet mirrored-sheet-mixin) region)
  (with-bounding-rectangle* (x1 y1 x2 y2 :width w :height h) region
    (change-window-size (sheet-direct-mirror sheet) x1 y1 w h)
    (values x1 y1 x2 y2)))

(defmethod enable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (show-window window)
    (prepare-surface window)))

(defmethod disable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (hide-window window)))

;;; The following functions are specific to top-level sheets.

(defmethod set-mirror-name
    ((port sdl2-port) (sheet top-level-sheet-mixin) name)
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (change-window-title window name)))

(defmethod set-mirror-icon
    ((port sdl2-port) (sheet top-level-sheet-mixin) icon)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (alx:if-let ((icon (sheet-icon sheet)))
      (let ((resource (ensure-resource (port (alx:ensure-car icon))
                        (sdl2-create-rgb-surface-from-image
                         ^clim-object :synchronize t))))
        (change-window-icon mirror resource))
      (log:warn "Unsupported operation: remove a window icon."))))

(defmethod shrink-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (minimize-window window)))

(defmethod unshrink-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (restore-window window)))

(defmethod raise-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (raise-window window)))

(defmethod bury-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (log:warn "Unsupported operation: BURY-MIRROR."))


;;; Requests
(define-sdl2-request create-window (title x y w h flags)
  (setf x (floor x) y (floor y) w (ceiling w) h (ceiling h))
  (let* ((flags (autowrap:mask-apply 'sdl-window-flags flags))
         (window (sdl2-ffi.functions:sdl-create-window
                  title x y w h flags)))
    (sdl2-ffi.functions:sdl-get-window-id window)))

(define-sdl2-request destroy-window (mirror)
  (free-sdl2-resource mirror)
  nil)

(define-sdl2-request change-window-title (mirror title)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-set-window-title window title)))

;;; FIXME SDL2 can't remove the icon(!).
(define-sdl2-request change-window-icon (mirror object)
  (let ((window (sdl2-mirror-window mirror))
        (icon (sdl2-image-surface object)))
    (sdl2-ffi.functions:sdl-set-window-icon window icon)))

(define-sdl2-request change-window-size (mirror x y w h)
  (let ((window (sdl2-mirror-window mirror)))
    (setf x (floor x) y (floor y) w (ceiling w) h (ceiling h))
    (sdl2-ffi.functions:sdl-set-window-position window x y)
    (sdl2-ffi.functions:sdl-set-window-size window w h)))

(define-sdl2-request hide-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-hide-window window)))

(define-sdl2-request show-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-show-window window)))

(define-sdl2-request minimize-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-minimize-window window)))

(define-sdl2-request maximize-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-maximize-window window)))

(define-sdl2-request restore-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-restore-window window)))

;;; Specified by SDL2 but doesn't seem to work on X11.
(define-sdl2-request raise-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-raise-window window)))

#+ (or) ;; Not specified by SDL2.
(define-sdl2-request bury-window (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-bury-window window)))
