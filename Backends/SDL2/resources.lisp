(in-package #:mcclim-sdl2)

(defclass resource-manager-mixin ()
  (;; A cursor is found by the list of :CURSOR and its design.
   (clim->resource                      ; clim (obj) -> resource
    :initform (make-hash-table :test #'equal :synchronized t))
   (sdl2->resource                      ; sdl2 (int) -> resource
    :initform (make-hash-table :synchronized t))
   (sdl2->manager                       ; sdl2 (int) -> manager (port)
    :allocation :class
    :initform (make-hash-table :synchronized t))))

(defmacro ensure-resource ((manager clim-object) &body body)
  (alx:once-only (manager)
    `(let ((^clim-object ,clim-object))
       (or (find-clim-resource ,manager ^clim-object)
           (register-resource ,manager (progn ,@body))))))

(defun register-resource (manager object)
  (with-slots (clim->resource sdl2->resource sdl2->manager) manager
    (let ((resource-id (sdl2-resource-id object))
          (clim-object (sdl2-resource-clim-object object)))
      (assert (and clim-object (null (gethash clim-object clim->resource))))
      (assert (or (null resource-id) (null (gethash resource-id sdl2->resource))))
      (when resource-id
        (setf (gethash resource-id sdl2->resource) object)
        (setf (gethash resource-id sdl2->manager) manager))
      (setf (gethash clim-object clim->resource) object))))

(defun deregister-resource (manager object)
  (with-slots (clim->resource sdl2->resource sdl2->manager) manager
    (remhash (sdl2-resource-id object) sdl2->resource)
    (remhash (sdl2-resource-id object) sdl2->manager)
    (remhash (sdl2-resource-clim-object object) clim->resource))
  nil)

;;; Note the difference between this and FIND-SDL2-RESOURCE. This function
;;; assumes that the manager we are looking for is always correct, while
;;; FIND-SDL2-RESOURCE does the roundtrip to fetch the real manager port.
(defun find-clim-resource (manager clim-object)
  (let ((object (gethash clim-object (slot-value manager 'clim->resource))))
    (if (and object (sdl2-resource-deallocated-p object))
        (deregister-resource manager object)
        object)))

(defun find-sdl2-resource (manager resource-id)
  (alx:when-let*
      ((real-manager (gethash resource-id (slot-value manager 'sdl2->manager)))
       (object (gethash resource-id (slot-value real-manager 'sdl2->resource))))
    (if (sdl2-resource-deallocated-p object)
        (deregister-resource real-manager object)
        (values object real-manager))))

(defun map-sdl2-resources (fun manager)
  (let ((resources (slot-value manager 'sdl2->resource)))
    (sb-ext:with-locked-hash-table (resources)
      (maphash fun resources))))

(defun free-resources (manager)
  (log:info "Freeing resources of ~s." manager)
  (loop with clim->resource = (slot-value manager 'clim->resource)
        with sdl2->resource = (slot-value manager 'sdl2->resource)
        with sdl2->manager = (slot-value manager 'sdl2->manager)
        for resource being each hash-value of clim->resource
        do (free-sdl2-resource resource)
           (remhash (sdl2-resource-id resource) sdl2->manager)
        finally (clrhash clim->resource)
                (clrhash sdl2->resource)))

(defmacro with-sdl2-window ((window port) id &body body)
  (multiple-value-bind (forms declarations)
      (alx:parse-body body :documentation nil)
    `(multiple-value-bind (,window ,port)
         (find-sdl2-resource *sdl2-port* ,id)
       ,@declarations
       (when ,window
         ,@forms))))


;;; An abstract resource class.

(defclass sdl2-resource ()
  ((deallocated-p :initform nil :accessor sdl2-resource-deallocated-p)
   (resource-id :initarg :resource-id :reader sdl2-resource-id) ;may be null
   (clim-object :initarg :clim-object :reader sdl2-resource-clim-object))
  (:default-initargs
   :resource-id nil
   :clim-object (error ":clim-object is a required argument.")))

(defgeneric free-sdl2-resource (object)
  (:method :around ((object sdl2-resource))
    (unless (sdl2-resource-deallocated-p object)
      (assert-sdl2-thread)
      (call-next-method)
      (setf (sdl2-resource-deallocated-p object) t))
    nil))


;;; Mirror stands for a connection between the SDL2 window and McCLIM sheet.
(defclass sdl2-mirror (sdl2-resource)
  ((window :initarg :window :reader sdl2-mirror-window)
   (clim-object :reader sdl2-mirror-sheet)
   (position :initarg :position :initform nil :accessor sdl2-mirror-position
             :documentation "The place last asked for, NIL if the window may be elsewhere.")
   (size :initarg :size :initform nil :accessor sdl2-mirror-size
         :documentation "The size last asked for, NIL if the window may have another.")
   (limits :initform nil :accessor sdl2-mirror-limits
           :documentation "The smallest and the largest size of the window as SDL2 knows them.")
   (unplaced-p :initarg :unplaced-p :initform nil :accessor sdl2-mirror-unplaced-p
               :documentation "True until the window is shown or gets a place.")
   (margins :initform '(0 0) :accessor sdl2-mirror-margins
            :documentation "The width at the left and the height at the top of the frame that the
window had before it was hidden.")
   (inside-placed-p :initform nil :accessor sdl2-mirror-inside-placed-p
                    :documentation "Whether the window manager was told that a place is that of the
inside of the window.")
   (show-order :initform nil :accessor sdl2-mirror-show-order
               :documentation "NIL when hidden, higher when shown later.")
   (focus-order :initform nil :accessor sdl2-mirror-focus-order
                :documentation "NIL before the window has the keyboard, higher when it got it later.")
   (minimized-p :initform nil :accessor sdl2-mirror-minimized-p)
   (restoring-p :initform nil :accessor sdl2-mirror-restoring-p
                :documentation "True if the program has asked for the minimized window back.")))

(defmacro with-existing-window ((window mirror) &body body)
  "Run BODY unless the window was destroyed after the request was made."
  `(unless (sdl2-resource-deallocated-p ,mirror)
     (let ((,window (sdl2-mirror-window ,mirror)))
       ,@body)))

(defun make-sdl2-mirror (class &key window-id window sheet position size unplaced-p)
  (climi::make-instance-for-setup class :resource-id window-id
                                        :clim-object sheet :window window
                                        :position position :size size
                                        :unplaced-p unplaced-p))

(defun sheet-frame (sheet)
  (when (typep sheet 'climi::top-level-sheet-pane)
    (pane-frame sheet)))

(defun window-kind (sheet)
  "What SHEET is for the window manager: a value of FIND-FRAME-TYPE or :MENU."
  (let ((frame (sheet-frame sheet)))
    (cond ((typep sheet 'unmanaged-sheet-mixin) :menu)
          ((null frame) nil)
          ((clime:find-frame-type frame))
          ((climi::frame-calling-frame frame) :dialog))))

(defun frame-placed-p (frame)
  (with-slots (climi::geometry-left climi::geometry-top
               climi::geometry-right climi::geometry-bottom)
      frame
    (and (or climi::geometry-left climi::geometry-right)
         (or climi::geometry-top climi::geometry-bottom))))

(defconstant +window-position-undefined+ #x1fff0000)

(defun create-window-of-kind (kind title x y width height flags)
  (flet ((set-hints (override type)
           (sdl2-ffi.functions:sdl-set-hint "SDL_X11_FORCE_OVERRIDE_REDIRECT" override)
           (sdl2-ffi.functions:sdl-set-hint "SDL_X11_WINDOW_TYPE" type)))
    (set-hints (if (member kind '(:menu :override-redirect)) "1" "")
               (case kind
                 (:menu "_NET_WM_WINDOW_TYPE_POPUP_MENU")
                 (:dialog "_NET_WM_WINDOW_TYPE_DIALOG")
                 (:dock "_NET_WM_WINDOW_TYPE_DOCK")
                 (t "")))
    (unwind-protect
         (sdl2-ffi.functions:sdl-create-window title x y width height flags)
      (set-hints "" ""))))

(defun describe-x11-window (window sheet)
  "Tell the window manager the class of WINDOW and the window it belongs to."
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (when display
      (let ((name (clime:sheet-name sheet)))
        (cffi:with-foreign-strings ((instance (string-downcase name))
                                    (class (string-capitalize name)))
          (cffi:with-foreign-object (hint :pointer 2)
            (setf (cffi:mem-aref hint :pointer 0) instance
                  (cffi:mem-aref hint :pointer 1) class)
            (call-x11 "XSetClassHint" display x11-window hint))))
      (alx:when-let* ((frame (sheet-frame sheet))
                      (owner (climi::frame-owner-window frame))
                      (mirror (sheet-direct-mirror owner)))
        (when (typep mirror 'sdl2-mirror)
          (with-existing-window (owner-window mirror)
            (call-x11 "XSetTransientForHint" display x11-window
                      (nth-value 1 (find-x11-window owner-window)))))))))

(defconstant +substructure-redirect-mask+ (ash 1 20))

(defun x11-window-state (display x11-window)
  "Whether X11-WINDOW is mapped, whether a client decides about the places of its children,
whether the window exists, and whether the windows around it are mapped too."
  (cffi:with-foreign-object (attributes :uint8 256)
    ;; The answer is a number of 32 bits, 0 for a window that is gone.
    (if (zerop (ldb (byte 32 0)
                    (cffi:pointer-address
                     (call-x11 "XGetWindowAttributes" display x11-window attributes))))
        (values nil nil nil nil)
        (values (plusp (cffi:mem-ref attributes :int 92))
                (logtest +substructure-redirect-mask+ (cffi:mem-ref attributes :long 96))
                t
                (= 2 (cffi:mem-ref attributes :int 92))))))

;;; The type XSizeHints of Xlib, on a machine with 64 bits.
(defconstant +size-hints-gravity-flag+ (ash 1 9))
(defconstant +north-west-gravity+ 1)
(defconstant +static-gravity+ 10)
(defconstant +x11-client-message+ 33)
(defconstant +substructure-mask+ (logior (ash 1 19) (ash 1 20))
  "Both masks for the children of a window, as window managers want them.")

(defun tell-gravity (window gravity)
  "Tell the window manager what the place of WINDOW means. Return true for a window of X11."
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (when display
      (cffi:with-foreign-objects ((hints :uint8 80) (supplied :long))
        (loop for index below 80 do (setf (cffi:mem-aref hints :uint8 index) 0))
        (call-x11 "XGetWMNormalHints" display x11-window hints supplied)
        (setf (cffi:mem-ref hints :long 0) (logior (cffi:mem-ref hints :long 0)
                                                   +size-hints-gravity-flag+)
              (cffi:mem-ref hints :int 72) gravity)
        (call-x11 "XSetWMNormalHints" display x11-window hints))
      t)))

;;; Openbox keeps the place that it knows when the gravity changes, but reads it by the new one. A new
;;; size would then move the window. This message has the gravity with the place.
(defun tell-place-of-inside (window)
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (when display
      (let ((root (call-x11 "XDefaultRootWindow" display)))
        (cffi:with-foreign-objects ((x :int) (y :int) (child :unsigned-long)
                                    (event :uint8 192))
          (call-x11 "XTranslateCoordinates" display x11-window root
                    (cffi:null-pointer) (cffi:null-pointer) x y child)
          (loop for index below 192 do (setf (cffi:mem-aref event :uint8 index) 0))
          (setf (cffi:mem-ref event :int) +x11-client-message+
                (cffi:mem-ref event :pointer 32) x11-window
                (cffi:mem-ref event :pointer 40)
                (cffi:with-foreign-string (name "_NET_MOVERESIZE_WINDOW")
                  (call-x11 "XInternAtom" display name))
                (cffi:mem-ref event :int 48) 32
                (cffi:mem-ref event :long 56) +place-of-inside+
                (cffi:mem-ref event :long 64) (cffi:mem-ref x :int)
                (cffi:mem-ref event :long 72) (cffi:mem-ref y :int))
          (call-x11 "XSendEvent" display root (cffi:null-pointer)
                    (cffi:make-pointer +substructure-mask+) event)
          (call-x11 "XFlush" display))))))

(defun move-x11-window (window x y)
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (flet ((int (number) (cffi:make-pointer (ldb (byte 32 0) number))))
      (call-x11 "XMoveWindow" display x11-window (int x) (int y)))
    (call-x11 "XFlush" display)))

(defun map-window (window position)
  "Map WINDOW at POSITION, a list, or where the window manager puts it if that is NIL. SDL2 maps
a window first and moves it afterwards, but it leaves a window alone that is mapped already.
Without a window manager a window without a position belongs where its sheet is."
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (when (and display (not (x11-window-state display x11-window)))
      (unless (or position
                  (nth-value 1 (x11-window-state display
                                                 (call-x11 "XDefaultRootWindow" display))))
        (setf position '(0 0)))
      (when position
        (destructuring-bind (x y) position
          (flet ((int (number) (cffi:make-pointer (ldb (byte 32 0) number))))
            (call-x11 "XMoveWindow" display x11-window (int x) (int y)))))
      (call-x11 "XMapRaised" display x11-window)
      (loop repeat 200
            until (multiple-value-bind (mapped-p redirect-p exists-p)
                      (x11-window-state display x11-window)
                    (declare (ignore redirect-p))
                    (or mapped-p (not exists-p)))
            do (sleep 1/1000)))))

(define-sdl2-request sdl2-create-mirror (class sheet title x y width height flags)
  (update-screen-size)
  ;; SDL2 hint for having long IME preedit text before a commit.
  (sdl2-ffi.functions:sdl-set-hint "SDL_IME_SUPPORT_EXTENDED_TEXT" "1")
  (setf x (floor x) y (floor y) width (ceiling width) height (ceiling height))
  (let* ((flags (autowrap:mask-apply 'sdl-window-flags flags))
         (kind (window-kind sheet))
         (frame (sheet-frame sheet))
         (unplaced-p (and frame (not (frame-placed-p frame))))
         (window (if unplaced-p
                     (create-window-of-kind kind title +window-position-undefined+
                                            +window-position-undefined+ width height flags)
                     (create-window-of-kind kind title x y width height flags)))
         (id (sdl2-ffi.functions:sdl-get-window-id window)))
    (watch-connection window)
    (unless (eq kind :menu)
      (describe-x11-window window sheet))
    (make-sdl2-mirror class :window-id id :window window :sheet sheet
                            :position (list x y) :size (list width height)
                            :unplaced-p unplaced-p)))

(defmethod free-sdl2-resource ((object sdl2-mirror))
  (let ((window (sdl2-mirror-window object)))
    (sdl2-ffi.functions:sdl-destroy-window window)
    (autowrap:invalidate window)))


;;; Converting designs to SDL2 surfaces is an operation that is required to
;;; produce the window icon, customize the pointer cursor, and in the case of
;;; a software renderer it may be used to draw on the sheet.
;;;
;;; This operation allocates foreign memory that must be freed afterwards. The
;;; caller is responsible for retaining the surface and freeing it when no
;;; longer necessary (i.e when the port or the window is destroyed).
(defclass sdl2-image (sdl2-resource)
  ((clim-object :reader sdl2-image-design)
   (carray :initarg :carray :reader sdl2-image-carray)
   (surface :initarg :surface :reader sdl2-image-surface)))

(defun make-sdl2-image (&key design surface carray)
  (make-instance 'sdl2-image :clim-object design :surface surface :carray carray))

;;; The resource is found by DESIGN and shows IMAGE, an image pattern.
(define-sdl2-request sdl2-create-rgb-surface-from-image (design image)
  (let* ((array (pattern-array image))
         (width (pattern-width image))
         (height (pattern-height image))
         (depth 32)                     ; ^ pattern-depth
         (pitch (* 4 width))
         (array-type `(:array :uint32 ,height ,width)))
    (let* ((c-array (cffi:foreign-array-alloc array array-type))
           (surface (sdl2-ffi.functions:sdl-create-rgb-surface-from
                     c-array width height depth pitch
                     #x00ff0000 #x0000ff00 #x000000ff #xff000000)))
      (make-sdl2-image :design design :surface surface :carray c-array))))

(define-sdl2-request sdl2-ensure-image (port design image)
  (ensure-resource (port design)
    (sdl2-create-rgb-surface-from-image design image)))

(defun find-icon-image (port sheet)
  "The SDL2 image for the icon of SHEET or NIL. The icon is a pattern or a list of them."
  (alx:when-let ((design (alx:ensure-car (sheet-icon sheet))))
    (sdl2-ensure-image port design (image-of-pattern design) :synchronize t)))

(defmethod free-sdl2-resource ((object sdl2-image))
  (let ((surface (sdl2-image-surface object))
        (carray (sdl2-image-carray object)))
    (sdl2-ffi.functions:sdl-free-surface surface)
    (cffi:foreign-array-free carray)
    (autowrap:invalidate surface)))


;;; Cursor maintains a image. We could reuse the design cache but it will be
;;; cleaner to have cursors in a separate collection.

(defclass sdl2-cursor (sdl2-resource)
  ((clim-object :reader sdl2-cursor-design)
   (image :initarg :image :reader sdl2-cursor-image)
   (cursor :initarg :cursor :reader sdl2-cursor-ptr)))

(defun make-sdl2-cursor (&key object image cursor)
  (make-instance 'sdl2-cursor :clim-object object :image image :cursor cursor))

;;; SDL2 (unlike CLIM) allows specifying "hot-x" and "hot-y" as a tip of the
;;; pointer. Perhaps this is a good opportunity for adding an extension.
(define-sdl2-request sdl2-create-color-cursor (design)
  (let* ((image (sdl2-create-rgb-surface-from-image design design))
         (surface (sdl2-image-surface image)) ;                      x y
         (cursor (sdl2-ffi.functions:sdl-create-color-cursor surface 0 0)))
    (make-sdl2-cursor :object (list :cursor design) :image image :cursor cursor)))

(define-sdl2-request sdl2-create-system-cursor (cursor-name)
  (let* ((cur-id (map-system-cursor cursor-name))
         (cursor (sdl2-ffi.functions:sdl-create-system-cursor cur-id)))
    (sdl2-ffi.functions:sdl-set-cursor cursor)
    (make-sdl2-cursor :object (list :cursor cursor-name) :image nil :cursor cursor)))

#+ (or) ;; black-white-transparent-inverted cursor.
(define-sdl2-request sdl2-create-cursor (data mask w h hot-x hot-y)
  (error "ENOTIMLEMENTED"))

(defmethod free-sdl2-resource ((object sdl2-cursor))
  (let ((cursor (sdl2-cursor-ptr object)))
    (alx:when-let ((image (sdl2-cursor-image object)))
      (free-sdl2-resource image))
    (sdl2-ffi.functions:sdl-free-cursor cursor)
    (autowrap:invalidate cursor)))
