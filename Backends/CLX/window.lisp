(in-package #:clim-clx)

;;; Window

(defconstant +icccm-withdrawn-state+ 0)
(defconstant +icccm-normal-state+ 1)
(defconstant +icccm-iconic-state+ 3)

(defclass clx-window-mirror (clx-mirror)
  ((shown-p
    :initform nil
    :accessor shown-p
    :documentation "Whether the window has appeared, so that its place is that of its inside.")
   (margins
    :initform '(0 0)
    :accessor margins
    :documentation "What WINDOW-FRAME-MARGINS gave before the window was hidden."))
  (:documentation "The mirror of a window on the screen, however a port draws in it."))

(defclass clx-window (clx-window-mirror)
  ((mirror
    :reader window)
   (sheet
    :reader sheet
    :initarg :sheet)
   (pixmap
    :initarg :pixmap
    :accessor pixmap)
   (buffering-p
    :initarg :buffering-p
    :accessor buffering-p)
   (last-move
    :initform nil
    :accessor last-move
    :documentation "The number of the last request that moved pixels of the window."))
  (:default-initargs :sheet (alexandria:required-argument :sheet)
                     :pixmap nil
                     :buffering-p nil))

(defmethod mirror-width ((mirror clx-window))
  (ceiling (bounding-rectangle-width (sheet-mirror-geometry (sheet mirror)))))

(defmethod mirror-height ((mirror clx-window))
  (ceiling (bounding-rectangle-height (sheet-mirror-geometry (sheet mirror)))))

(defmethod clx-drawable ((object clx-window))
  (if (buffering-p object)
      (clx-drawable (pixmap object))
      (window object)))

(defmethod (setf buffering-p) :before (new-value (mirror clx-window))
  (when (and new-value (null (buffering-p mirror)))
    (let* ((width (mirror-width mirror))
           (height (mirror-height mirror))
           (pixmap (ensure-pixmap mirror (pixmap mirror) width height)))
      (setf (pixmap mirror) pixmap)
      (%drawable-copy-area (clx-drawable mirror) 0 0
                           width height
                           (clx-drawable pixmap) 0 0))))

(defun swap-buffers (mirror)
  (let ((pixmap (pixmap mirror)))
    (%drawable-copy-area (clx-drawable pixmap) 0 0
                         (pixmap-width pixmap)
                         (pixmap-height pixmap)
                         (window mirror) 0 0)))

(defmethod move-mirror-pixels ((port clx-basic-port) sheet x1 y1 x2 y2 dx dy)
  (let ((mirror (sheet-direct-mirror sheet))
        (display (clx-port-display port)))
    (when (and (typep mirror 'clx-window) (not (buffering-p mirror)))
      (let ((window (window mirror)))
        (xlib:with-display (display)
          (%drawable-copy-area window x1 y1 (- x2 x1) (- y2 y1) window (+ x1 dx) (+ y1 dy))
          (setf (last-move mirror) (xlib::buffer-request-number display))))
      t)))

(defun moved-after-p (mirror sequence)
  "Whether pixels were moved after the server sent the event with the number SEQUENCE. Both
numbers have 16 bits."
  (when-let ((last-move (and (typep mirror 'clx-window) (last-move mirror))))
    (< 0 (ldb (byte 16 0) (- last-move sequence)) (expt 2 15))))

;;; Return a string in which every non-STANDARD-CHAR in STRING has been
;;; replaced with #\_. The result is guaranteed to be an ASCII string.
(defun %ensure-standard-characters (string)
  (substitute-if-not #\_ (alexandria:of-type 'standard-char) string))

(defun %set-window-name (window name)
  (setf (xlib:wm-name window) (%ensure-standard-characters name))
  (xlib:change-property window
                        :_NET_WM_NAME
                        (babel:string-to-octets name :encoding :utf-8)
                        :UTF8_STRING 8))

(defun %set-window-icon-name (window icon-name)
  (setf (xlib:wm-icon-name window) (%ensure-standard-characters icon-name))
  (xlib:change-property window
                        :_NET_WM_ICON_NAME
                        (babel:string-to-octets icon-name :encoding :utf-8)
                        :UTF8_STRING 8))

(defmethod set-mirror-name
    ((port clx-basic-port) (sheet mirrored-sheet-mixin) name)
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (let ((window (window mirror)))
      (%set-window-name window name)
      (%set-window-icon-name window name)
      (xlib:display-force-output (xlib:drawable-display window)))))

;;; The format of the _NET_WM_ICON property is described in
;;; "Application Window Properties" section of the "Extended Window
;;; Manager Hints" specification:
;;; https://specifications.freedesktop.org/wm-spec/1.5/ar01s05.html#idm45766085139216
(defun %mirror-install-icons (window icons)
  ;; The initial size of 2 bytes for the width and height plus 16 x 16
  ;; bytes for the pixels of a single icon is just a guess. The vector
  ;; is extended dynamically for larger and/or multiple icons.
  (if (typep icons 'sequence)
      (when (alexandria:emptyp icons)
        (return-from %mirror-install-icons
          (xlib:delete-property window :_NET_WM_ICON)))
      (setf icons (list icons)))
  (let ((bytes (make-array (+ 2 (* 16 16)) :element-type '(unsigned-byte 32)
                                           :adjustable t :fill-pointer 0)))
    (flet ((pack-icon (icon)
             (let* ((icon (image-of-pattern icon))
                    (width (pattern-width icon))
                    (height (pattern-height icon))
                    (pixel-count (* width height))
                    (pixels (clime:pattern-array icon)))
               ;; For each icon, the first two elements contain the
               ;; width and the height respectively. The remaining
               ;; elements contain the icon pixels represented in an
               ;; ARGB pixel format.
               (vector-push-extend width bytes)
               (vector-push-extend height bytes)
               (loop for i below pixel-count
                     do (vector-push-extend
                         (row-major-aref pixels i) bytes)))))
      ;; Pack the one or more icons in ICONS into the BYTES vector.
      (mapc #'pack-icon icons))
    (xlib:change-property window :_NET_WM_ICON bytes :cardinal 32)))

(defmethod set-mirror-icon
    ((port clx-basic-port) (sheet mirrored-sheet-mixin) icon)
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (%mirror-install-icons (window mirror) icon)))

(defmethod set-mirror-geometry
    ((port clx-basic-port) (sheet mirrored-sheet-mixin) region)
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (with-bounding-rectangle* (x1 y1 x2 y2 :width w :height h) region
      (with-bounding-rectangle* (ox1 oy1 :width ow :height oh) (sheet-mirror-geometry sheet)
        (let ((window (window mirror))
              (resized (or (/= w ow) (/= h oh))))
          (when (and resized
                     (typep sheet 'top-level-sheet-pane)
                     (xlib:wm-normal-hints window))
            (tell-window-manager-about-space-requirements
             sheet :width w :height h :old-width ow :old-height oh))
          ;; One request for all of it, or the window would have a third geometry in between.
          (xlib:with-state (window)
            (when (or (/= x1 ox1) (/= y1 oy1))
              (setf (xlib:drawable-x window) (round-coordinate x1)
                    (xlib:drawable-y window) (round-coordinate y1)))
            (when resized
              (setf (xlib:drawable-width window) (round-coordinate w)
                    (xlib:drawable-height window) (round-coordinate h))))))
      (values x1 y1 x2 y2))))

(defmethod destroy-mirror ((port clx-basic-port) (sheet mirrored-sheet-mixin))
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (release-mirror-resources mirror)
    (let ((window (window mirror)))
      (remf (xlib:window-plist window) 'sheet)
      (xlib:destroy-window window)
      (xlib:display-force-output (clx-port-display port)))
    (when-let ((pixmap (pixmap mirror)))
      (deallocate-pixmap pixmap))
    (xlib:display-force-output (clx-port-display port))))

(defmethod raise-mirror ((port clx-basic-port) (sheet basic-sheet))
  (when-let ((mirror (sheet-mirror sheet)))
    (setf (xlib:window-priority (window mirror)) :above)
    (xlib:display-force-output (clx-port-display port))))

(defmethod bury-mirror ((port clx-basic-port) (sheet basic-sheet))
  (when-let ((mirror (sheet-mirror sheet)))
    (setf (xlib:window-priority (window mirror)) :below)
    (xlib:display-force-output (clx-port-display port))))

;;; Openbox leaves a window that is shown again where it is. I3 puts the whole window at the place in
;;; the hints.
(defmethod enable-mirror :before ((port clx-basic-port) (sheet top-level-sheet-pane))
  (let ((mirror (sheet-direct-mirror sheet)))
    (when (and mirror (shown-p mirror))
      (when-let ((hints (xlib:wm-normal-hints (window mirror))))
        (with-bounding-rectangle* (x y) (sheet-mirror-geometry sheet)
          (destructuring-bind (left top) (margins mirror)
            (setf (xlib:wm-size-hints-user-specified-position-p hints) t
                  (xlib:wm-size-hints-x hints) (- (round-coordinate x) left)
                  (xlib:wm-size-hints-y hints) (- (round-coordinate y) top)
                  (xlib:wm-normal-hints (window mirror)) hints)))))))

(defmethod disable-mirror :before ((port clx-basic-port) (sheet top-level-sheet-pane))
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (setf (margins mirror) (multiple-value-list (window-frame-margins port sheet)))))

(defmethod enable-mirror ((port clx-basic-port) (sheet mirrored-sheet-mixin))
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (xlib:map-window (window mirror))
    (xlib:display-force-output (clx-port-display port))))

;;; Openbox keeps the place that it knows when the gravity changes, but reads it by the new one. A new
;;; size would then move the window. This message has the gravity with the place.
(defun tell-place-of-inside (window root)
  (multiple-value-bind (x y) (xlib:translate-coordinates window 0 0 root)
    (when x
      (xlib:send-event root :client-message '(:substructure-redirect :substructure-notify)
                       :window window :type :_NET_MOVERESIZE_WINDOW :format 32
                       :data (list climb:+place-of-inside+
                                   (ldb (byte 32 0) x) (ldb (byte 32 0) y) 0 0)))))

;;; A window manager reads the hints when it gets to them. If they said this before the window has
;;; appeared, a new frame could be placed by its inside.
(defmethod note-window-shown ((port clx-basic-port) (sheet top-level-sheet-pane))
  (let ((mirror (sheet-direct-mirror sheet)))
    (unless (shown-p mirror)
      (setf (shown-p mirror) t)
      (when-let ((hints (xlib:wm-normal-hints (window mirror))))
        (setf (xlib:wm-size-hints-win-gravity hints) :static
              (xlib:wm-normal-hints (window mirror)) hints)
        (tell-place-of-inside (window mirror) (clx-port-window port))
        (xlib:display-force-output (clx-port-display port))))))

(defmethod window-frame-margins ((port clx-basic-port) (sheet top-level-sheet-pane))
  (let ((mirror (sheet-direct-mirror sheet)))
    (destructuring-bind (&optional (left 0) right (top 0) bottom)
        (when (shown-p mirror)
          (xlib:get-property (window mirror) :_NET_FRAME_EXTENTS))
      (declare (ignore right bottom))
      (values left top))))

(defmethod disable-mirror ((port clx-basic-port) (sheet mirrored-sheet-mixin))
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (xlib:unmap-window (window mirror))
    (xlib:display-force-output (clx-port-display port))))

(defmethod shrink-mirror ((port clx-basic-port) (sheet mirrored-sheet-mixin))
  ;; Not all x11 window-managers iconify windows (in particular many
  ;; tiling window-managers). In those window managers, after the call
  ;; of shrink-frame McClim think that the frame is iconified but it
  ;; is not. -- admich 2021-08-21
  (when-let ((window (window (sheet-direct-mirror sheet))))
    (let ((wm-state (car (xlib:get-property window :WM_STATE))))
      (cond
        ((or (eq +icccm-withdrawn-state+ wm-state) (not wm-state))
         (let ((hints (xlib:wm-hints window)))
           (setf (xlib:wm-hints-initial-state hints) :iconic)
           (setf (xlib:wm-hints window) hints)
           (xlib:map-window window)
           (xlib:display-force-output (clx-port-display port))))
        ((eq +icccm-normal-state+ wm-state)
         (xlib:iconify-window window (clx-port-screen port))
         (xlib:display-force-output (clx-port-display port)))
        ((eq +icccm-iconic-state+ wm-state) nil)))))
