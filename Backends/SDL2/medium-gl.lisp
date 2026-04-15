;;; WARNING this port is junky at best. It was quickly put together to show that
;;; McCLIM can render inside OpenGL -- there are many kludges and hacks without
;;; any regard to performance. Also note that there is a more robust OpenGL port
;;; in works, so before starting hacking on this ask the devs - where are we?
;;;
;;; What works:
;;; - RGBA inks
;;; - rectangle clipping
;;; - all drawing primitives
;;; - alpha blending
;;; - rhombus clip that signifies that it is a testing code
;;;
;;; What is (semi-)broken:
;;; - all imaginable inks
;;; - clipping to anything but a rectangle
;;; - port-force-output is stubbed
;;; - invoke-with-output-buffering is hacked and does not respect flags
;;; - ttf fonts are rendered thrpough polygons (performance sinkhole)
;;; - no depth test (nor do we change drawing depth) -- unexpected order
;;; - no support for pixmaps/textures
;;; - event handling and repainting are synchronuous in sdl2 thread
;;; - more likely than note -- much more!

(in-package #:mcclim-sdl2)

;;; There isn't much benefit from making a single port managing different types
;;; of mirrors. On the other hand it makes the logic more complex, so settling
;;; on a separate port class is the sanest choice for that.
(defclass sdl2-gl-port (mcclim-truetype:ttf-port-mixin sdl2-port) ())

;;; GL context doesn't need to be in the main thread, but it must not change the
;;; thread it has been created in. For now we'll render in the port thread.
(defclass sdl2-gl-mirror (sdl2-mirror)
  ((gl-context :initarg :gl-context :accessor gl-context :initform nil)))

(defclass sdl2-gl-medium (mcclim-truetype:ttf-medium-mixin basic-medium) ())

(defmethod find-port-type ((port (eql :sdl2-opengl)))
  (values 'sdl2-gl-port 'parse-server-path))

(define-sdl2-request create-gl-context (mirror)
  (let ((window (sdl2-mirror-window mirror))
        (context (gl-context mirror)))
    (when context
      (sdl2:gl-delete-context context))
    (setf (gl-context mirror) (sdl2:gl-create-context window))))

(defmethod free-sdl2-resource :before ((self sdl2-gl-mirror))
  (let ((context (gl-context self)))
    (setf (gl-context self) nil)
    (sdl2:gl-delete-context context)))

(defmethod realize-mirror ((port sdl2-gl-port) (sheet unmanaged-sheet-mixin))
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-multisamplebuffers+ 1)
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-multisamplesamples+ 4)
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-stencil-size+ 1)
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title "(McCLIM)")
           (flags '(:borderless :opengl))
           (mirror (sdl2-create-mirror
                    'sdl2-gl-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (create-gl-context mirror :synchronize t)
      mirror)))

(defmethod realize-mirror ((port sdl2-gl-port) (sheet top-level-sheet-mixin))
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-multisamplebuffers+ 1)
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-multisamplesamples+ 4)
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-stencil-size+ 1)
  ;; (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-doublebuffer+ 0)
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title (sheet-pretty-name sheet))
           (flags '(:hidden :resizable :opengl))
           (mirror (sdl2-create-mirror
                    'sdl2-gl-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (alx:when-let ((icon (sheet-icon sheet)))
        (let ((resource (ensure-resource (port (alx:ensure-car icon))
                          (sdl2-create-rgb-surface-from-image
                           ^clim-object :synchronize t))))
          (change-window-icon mirror resource)))
      (create-gl-context mirror :synchronize t)
      mirror)))

;;; Windows in SDL2 have surfaces; and different rendering mechanisms work with
;;; different surfaces. That's why the medium depends on the actual mirror.
(defmethod make-medium ((port sdl2-gl-port) sheet)
  (make-instance 'sdl2-gl-medium :port port :sheet sheet))

(defun gl-draw-rhombus (x y rad ink)
  (gl:begin :polygon)
  (when ink
    (multiple-value-bind (r g b a) (clime:color-rgba ink)
      (gl:color r g b a)))
  (gl:vertex x (- y rad))
  (gl:vertex (+ x rad) y)
  (gl:vertex x (+ y rad))
  (gl:vertex (- x rad) y)
  (gl:end)
  (gl:flush))

(defun gl-draw-rectangle (x1 y1 x2 y2)
  (gl:begin :polygon)
  (gl:vertex x1 y1)
  (gl:vertex x1 y2)
  (gl:vertex x2 y2)
  (gl:vertex x2 y1)
  (gl:end)
  (gl:flush))

;;; This is our way of saying yyiha :)
(defun gl-rotate-plane (angle cx cy cz x y z)
  (gl:translate cx cy cz)
  (gl:rotate angle x y z)
  (gl:translate (- cx) (- cy) (- cz)))

(defmethod put-mirror-geometry :after
    ((port sdl2-gl-port) (sheet mirrored-sheet-mixin) region)
  (log:warn "put mirror geomery :after (sdl2-gl-port)")
  (gl-update-view (sheet-mirror sheet) region :synchronize t))

(defmethod enable-mirror ((port sdl2-gl-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (show-window window)
    (gl-update-view window (sheet-device-region sheet) :synchronize t)))

(define-sdl2-request gl-update-view (mirror region)
  (create-gl-context mirror)
  (let* ((window (sdl2-mirror-window mirror))
         (gl-context (gl-context mirror)))
    (multiple-value-bind (ws hs) (get-window-size mirror)
      (sdl2:gl-make-current window gl-context)
      (gl:viewport 0 0 ws hs)
      (gl:matrix-mode :projection)
      (gl:ortho 0 ws hs 0 -1000 +1000)
      (gl:matrix-mode :modelview)
      (gl:load-identity))))

;;; FIXME PUSH-USER-DATA (called by DEFINE-SDL2-REQUEST) calls ADD-USER-DATA
;;; that accesses non-synchronized hash table. A bug in cl-sdl2 (not SDL2).
(defparameter *angle* 0)

(define-sdl2-request gl-draw-polygon (medium coords closed filled)
  (let* ((mirror (medium-drawable medium))
         (window (sdl2-mirror-window mirror))
         (gl-context (gl-context mirror))
         (device-region (medium-device-region medium)))
    (sdl2:gl-make-current window gl-context)
    (gl:load-identity)
    (with-bounding-rectangle* (:center-x cx :center-y cy) device-region
      (gl-rotate-plane *angle* cx cy 0 +1 -1 0))

    (gl-draw-rhombus 100 100 50 +dark-green+)

    (gl:begin (if filled :polygon (if closed :line-loop :line-strip)))
    (multiple-value-bind (r g b a) (handler-case (color-rgba (medium-ink medium))
                                     (error (c)
                                       (declare (ignore c))
                                       (values .5 .2 .5 .2)))
      (gl:color r g b a))
    (let ((tr (medium-device-transformation medium)))
      (climi::do-sequence ((x y) coords)
        (multiple-value-setq (x y) (transform-position tr x y))
        (gl:vertex x y)))
    (gl:end)
    (gl:flush)
    (gl:load-identity)
    (gl-draw-rhombus 100 100 25 +dark-blue+)))

(define-sdl2-request gl-start-stencil (medium)
  ;; configure stencil
  (let ((device-region (medium-device-region medium)))
    (gl:load-identity)
    (with-bounding-rectangle* (x1 y1 x2 y2 :center-x cx :center-y cy) device-region
      (gl-rotate-plane *angle* cx cy 0 +1 -1 0)

      (gl:enable :blend)
      (gl:blend-func :src-alpha :one-minus-src-alpha)

      (gl:enable :stencil-test)

      (gl:stencil-func :always 1 #xff)
      (gl:stencil-op :replace :replace :replace)

      (gl:stencil-mask #xff)
      (gl:clear :stencil-buffer)
      (gl:color-mask nil nil nil nil)

      ;; (draw-design medium device-region )
      (gl-draw-rectangle x1 y1 x2 y2)

      (gl:color-mask t t t t)
      (gl:stencil-mask #x00)
      (gl:stencil-op :keep :keep :keep)
      (gl:stencil-func :equal 1 #xff))
    ))

(define-sdl2-request gl-stop-stencil ()
  (gl:disable :stencil-test))

;;; Here's the kicker -- Wayland doesn't show a window until the first render.
;;; See [https://github.com/libsdl-org/SDL/issues/6074].
(defvar *buffering-p* nil)
(defmethod invoke-with-output-buffered ((medium sdl2-gl-medium) cont
                                        &optional buffered-p)
  (declare (ignore buffered-p))

  (when (sheet-direct-mirror (medium-sheet medium))
    (gl:clear :color-buffer))

  (if *buffering-p*
      (funcall cont)
      (let ((*buffering-p* t))
        (funcall cont)
        (medium-finish-output medium))))

;;; FIXME we should /always/ rasterize to polygons, even unfilled lines. That's
;;; because GL:LINE-WIDTH and company are deprecated and absent in OpenGL Core.
(defmethod medium-draw-polygon* ((medium sdl2-gl-medium) coords closed filled)
  (gl-start-stencil medium :synchronize t)
  (gl-draw-polygon medium coords closed filled :synchronize t)
  (gl-stop-stencil :synchronize t))

;;; FIXME currently we rely on TTF fallback that rasterizes glyphs to polygons.
;;; This is very inefficient. We can speed things up by:
;;; - caching polygons -- extension of this hacky fallback implementation
;;; - introducing a glyph atlas in a texture -- contemporary approach
;;; - represent glyphs as signed distance fields -- modern approach
#+ (or)
(defmethod medium-draw-text* ((medium sdl2-gl-medium) string x y
                              start end align-x align-y
                              toward-x toward-y transform-glyphs)
  (call-next-method))

(define-sdl2-request gl-draw-finish (mirror)
  (sdl2:gl-swap-window (sdl2-mirror-window mirror)))

(defmethod medium-finish-output ((medium sdl2-gl-medium))
  (gl-draw-finish (medium-drawable medium) :synchronize t))

(defmethod medium-foroce-output ((medium sdl2-gl-medium))
  (gl-draw-finish (medium-drawable medium) :synchronize t))

;;; FIXME enabling these flushes leads to a flicker with double buffering, most
;;; notably when the pointer is moving over the surface. Rethink the approach.
(defmethod port-force-output ((port sdl2-gl-port))
  #+ (or)
  (flet ((sync (id resource)
           (declare (ignore id))
           (when (typep resource 'sdl2-mirror)
             (gl-draw-finish resource :synchronize t))))
    (map-sdl2-resources #'sync port)))


;;; Smoke test curbed from sdl2-examples and modified to allow to estabilishing
;;; the performance baseline and other experiments.
(define-sdl2-request test-gl ()
  (sdl2:gl-set-attr sdl2-ffi:+sdl-gl-stencil-size+ 1)
  (sdl2:with-window (win :flags '(:shown :opengl))
    (sdl2:with-gl-context (gl-context win)
      (gl:viewport 0 0 800 600)
      (gl:matrix-mode :projection)
      (gl:ortho -2 2 -2 2 -2 2)
      (gl:matrix-mode :modelview)

      (gl:blend-func :src-alpha :one-minus-src-alpha)
      (gl:depth-func :less)

      (gl:enable :blend)
      (gl:enable :stencil-test)

      (loop with now = (get-internal-real-time)
            with cnt = 120
            repeat cnt do
              (gl:load-identity)
              (gl:rotate 30 1 1 0)
              (gl:clear-color 0.0 0.0 0.1 1.0)

              (gl:clear :stencil-buffer :color-buffer)
              (gl:stencil-func :always 1 #xff)
              (gl:stencil-op :replace :replace :replace)
              (gl:stencil-mask #xff)

              (gl:begin :quads)
              (gl:vertex -1.0 -1.0 0)
              (gl:vertex +1.0 -1.0 0)
              (gl:vertex +1.0 +1.0 0)
              (gl:vertex -1.0 +1.0 0)
              (gl:end)

              (gl:stencil-op :keep :keep :keep)

              ;; (gl:clear-color 0.0 0.0 0.1 1.0)
              (gl:clear :color-buffer)

              (gl:stencil-func :always 1 #xff)
              (gl:begin :line-loop)
              (gl:color 1.0 1.0 1.0 1.0)
              (gl:vertex -1.0 -1.0 0)
              (gl:vertex +1.0 -1.0 0)
              (gl:vertex +1.0 +1.0 0)
              (gl:vertex -1.0 +1.0 0)
              (gl:end)

              (gl:stencil-func :equal 1 #xff)
              (gl:begin :quads)
              (gl:color .2 .2 .2 .5)
              (gl:vertex -1.0 -1.0 -1.0)
              (gl:vertex +1.0 -1.0 -1.0)
              (gl:vertex +1.0 +1.0 -1.0)
              (gl:vertex -1.0 +1.0 -1.0)

              (gl:color .4 .2 .2 .5)
              (gl:vertex -1.0 -1.0 +1.0)
              (gl:vertex +1.0 -1.0 +1.0)
              (gl:vertex +1.0 +1.0 +1.0)
              (gl:vertex -1.0 +1.0 +1.0)
              (gl:end)


              (gl:begin :lines)

              (gl:color 1.0 0.0 0.0)
              (gl:vertex 0.0 0.0)
              (gl:vertex 2.0 0.0)

              (gl:color 0.0 1.0 0.0)
              (gl:vertex 0.0 0.0)
              (gl:vertex 0.0 2.0)

              (gl:color 0.0 0.0 1.0)
              (gl:vertex 0.0 0.0 0.0)
              (gl:vertex 0.0 0.0 2.0)

              (gl:end)

              (gl:flush)
              (sdl2:gl-swap-window win)
            finally (let ((sec (/ (- (get-internal-real-time) now)
                                  internal-time-units-per-second)))
                      (log:info "~a fps" (float (/ cnt sec))))
                    (sleep 3)))))
