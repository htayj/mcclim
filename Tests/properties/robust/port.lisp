(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.robust :in :mcclim.properties)

;;; The scripted window server of the sheets module for whole frames. The null
;;; variant has no pixels. In the raster variant each window has an image.

(defparameter *robust-idle-calls* 2000
  "How often the application may ask for events before it blocks.")

(defclass robust-port-mixin ()
  ((calls :initform 0 :accessor robust-port-calls
          :documentation "Requests for events since the last input that waited for
the application to block.")))

(defun robust-run-inputs (port)
  "Run the next thunk of the script and those that arrive together with it."
  (let ((next (pop (sheets-port-script port))))
    (funcall (if (functionp next) next (second next)))
    (sheets-pump-port port)
    (loop while (functionp (first (sheets-port-script port)))
          do (funcall (pop (sheets-port-script port)))
             (sheets-pump-port port))))

;;; Input may queue an event without the server, so the application looks at its
;;; queue again after each input.
(defmethod process-next-event ((port robust-port-mixin) &key wait-function timeout)
  (holds (<= (incf (robust-port-calls port)) *robust-idle-calls*)
         "the event loop is stuck")
  (let ((blocking (or (null timeout) (plusp timeout)))
        (next (first (sheets-port-script port))))
    (cond ((and wait-function (funcall wait-function))
           (values nil :wait-function))
          ((sheets-port-pending port)
           (sheets-pump-port port)
           t)
          ((or (functionp next) (and next blocking))
           (robust-run-inputs port)
           t)
          (blocking
           (throw 'sheets-script-exhausted :exhausted))
          (t
           (values nil :timeout)))))

;;; Windows have whole numbers of pixels.
(defmethod climb:set-mirror-geometry :around ((port robust-port-mixin) sheet region)
  (with-bounding-rectangle* (x y :width width :height height) region
    (let ((x (round x)) (y (round y)))
      (call-next-method port sheet
                        (make-bounding-rectangle x y (+ x (max 1 (round width)))
                                                 (+ y (max 1 (round height))))))))

(defclass robust-null-port (robust-port-mixin sheets-port) ())

(defmethod climb:find-port-type ((type (eql :robust-null)))
  (values 'robust-null-port 'identity))

(defstruct (robust-window (:include sheets-window) (:copier nil) (:predicate nil))
  (image nil)
  (state (aa:make-state))
  (mcclim-render::image-lock (clim-sys:make-lock "image")))

(defmethod mcclim-render::image-mirror-image ((window robust-window))
  (robust-window-image window))

(defmethod (setf mcclim-render::image-mirror-image) (image (window robust-window))
  (setf (robust-window-image window) image))

(defmethod mcclim-render::image-mirror-state ((window robust-window))
  (robust-window-state window))

(defclass robust-raster-port (robust-port-mixin sheets-port mcclim-raster-image::raster-image-port)
  ())

(defmethod climb:find-port-type ((type (eql :robust-raster)))
  (values 'robust-raster-port 'identity))

(defmethod make-medium ((port robust-raster-port) sheet)
  (make-instance 'mcclim-raster-image::raster-image-medium :port port :sheet sheet))

(defvar *robust-font-port* nil
  "The null port has no fonts, so a raster port that lives as long as the image
finds them for every scripted one.")

(defun robust-font-port ()
  (or *robust-font-port*
      (setf *robust-font-port* (make-instance 'mcclim-raster-image::raster-image-port
                                              :server-path '(:raster)))))

(defmethod climb:text-style-mapping ((port robust-raster-port) text-style
                                     &optional character-set window)
  (climb:text-style-mapping (robust-font-port) text-style character-set window))

(defmethod (setf climb:text-style-mapping) (mapping (port robust-raster-port) (text-style text-style)
                                            &optional character-set window)
  (declare (ignore character-set window))
  (climi::set-shared-entry (climi::port-text-style-mappings port) text-style mapping))

(defmethod realize-mirror ((port robust-raster-port) (sheet mirrored-sheet-mixin))
  (let ((parent (sheet-mirror (sheet-parent sheet))))
    (with-bounding-rectangle* (x y :width width :height height)
        (climi::sheet-mirror-geometry sheet)
      (let ((window (make-robust-window :id (incf (sheets-port-window-count port))
                                        :sheet sheet :parent parent
                                        :x x :y y :width width :height height
                                        :mapped (sheet-enabled-p sheet))))
        (push window (sheets-window-children parent))
        (push window (sheets-port-live-windows port))
        (when (sheet-enabled-p sheet)
          (sheets-note-server-change port))
        window))))

(defun robust-call-with-port (server-path function)
  (let ((clim-sys:*multiprocessing-p* nil)
        (climi::*all-ports* '())
        (climi::*default-frame-manager* nil))
    (let ((port (find-port :server-path server-path)))
      (setf (sheets-port-echo-p port) t
            (sheets-port-burst-p port) t)
      (unwind-protect (funcall function port)
        (destroy-port port)))))

;;; What the server does without the application asking for it

(defun robust-server-resize (port window width height)
  "The window manager gives WINDOW a new size, which loses its contents."
  (setf (sheets-window-width window) width
        (sheets-window-height window) height)
  (when (typep window 'robust-window)
    (mcclim-render::%create-mirror-image window width height))
  (sheets-send-server-event port :configure window
                            :x (sheets-window-x window) :y (sheets-window-y window)
                            :width width :height height)
  (sheets-send-server-event port :repaint window :width width :height height)
  (sheets-update-pointer-window port))

(defparameter *robust-garbage* #xFFFF00FF)

(defun robust-fill-image (image x1 y1 x2 y2)
  (let ((array (climi::pattern-array image)))
    (loop for y from (max 0 y1) below (min y2 (array-dimension array 0))
          do (loop for x from (max 0 x1) below (min x2 (array-dimension array 1))
                   do (setf (aref array y x) *robust-garbage*)))))

(defun robust-server-expose (port window x y width height)
  "Something covered a part of WINDOW and is gone."
  (when (typep window 'robust-window)
    (robust-fill-image (robust-window-image window) x y (+ x width) (+ y height)))
  (sheets-send-server-event port :repaint window :x x :y y :width width :height height))

(defun robust-server-map (port window mapped)
  (unless (eq (and mapped t) (and (sheets-window-mapped window) t))
    (setf (sheets-window-mapped window) mapped)
    (sheets-send-server-event port (if mapped :map :unmap) window)
    (when mapped
      (robust-server-expose port window 0 0
                            (ceiling (sheets-window-width window))
                            (ceiling (sheets-window-height window))))
    (sheets-update-pointer-window port)))

(defparameter *robust-keys*
  '((:a #\a) (:q #\q) (:one #\1) (:space #\Space) (:comma #\,) (:colon #\:)
    (:return #\Return) (:tab #\Tab) (:backspace #\Backspace) (:escape #\Escape)
    (:delete #\Delete)
    (:left nil) (:right nil) (:up nil) (:down nil) (:home nil) (:end nil)
    (:f1 nil) (:f3 nil)
    (:control-a #\a :control) (:control-c #\c :control) (:control-e #\e :control)
    (:control-k #\k :control) (:control-u #\u :control) (:control-y #\y :control)
    (:control-space #\Space :control) (:control-slash #\/ :control)
    (:control-question #\? :control)
    (:meta-b #\b :meta) (:meta-n #\n :meta) (:meta-p #\p :meta) (:meta-y #\y :meta))
  "Name, character and modifier.")

(defun robust-key-name (name character modifier)
  (cond ((null modifier) (if (and character (graphic-char-p character))
                             (alexandria:make-keyword (string character))
                             name))
        (t (alexandria:make-keyword (string character)))))

(defun robust-press-key (port window name character modifiers)
  (dolist (class '(key-press-event key-release-event))
    (distribute-event port (make-instance class :sheet (sheets-window-sheet window)
                                                :key-name name :key-character character
                                                :key-code 0
                                                :modifier-state modifiers))))

(defun robust-send-character (port window character)
  (robust-press-key port window (alexandria:make-keyword (string character)) character 0))

(defun robust-send-key (port window key)
  (destructuring-bind (name character &optional modifier) (assoc key *robust-keys*)
    (robust-press-key port window (robust-key-name name character modifier) character
                      (ecase modifier
                        ((nil) 0)
                        (:control +control-key+)
                        (:meta +meta-key+)))))

(defun robust-send-scroll (port button)
  (let ((window (sheets-event-window port)))
    (when window
      (multiple-value-bind (x y) (sheets-window-pointer-position port window)
        (distribute-event port (make-instance 'pointer-scroll-event
                                              :sheet (sheets-window-sheet window)
                                              :pointer (port-pointer port)
                                              :x x :y y :button button
                                              :delta-x 0
                                              :delta-y (if (= button +pointer-wheel-up+) -1 1)))))))

;;; Pixels

(defun robust-window-pixels (window)
  (alexandria:copy-array (climi::pattern-array (robust-window-image window))))

(defun robust-differences (window function)
  "Call FUNCTION. Return NIL if WINDOW shows the same as before, else an array with 1
for each pixel that changed."
  (let ((before (robust-window-pixels window)))
    (funcall function)
    (let ((after (climi::pattern-array (robust-window-image window))))
      (unless (equalp before after)
        (let ((differences (make-array (array-dimensions before) :element-type 'bit
                                                                 :initial-element 0)))
          (dotimes (index (array-total-size before) differences)
            (unless (= (row-major-aref after index) (row-major-aref before index))
              (setf (row-major-aref differences index) 1))))))))

(defun robust-repaint-differences (window)
  "What changes when WINDOW is filled with garbage and repainted."
  (let* ((image (robust-window-image window))
         (width (image-width image))
         (height (image-height image))
         (sheet (sheets-window-sheet window)))
    (robust-differences window
                        (lambda ()
                          (robust-fill-image image 0 0 width height)
                          (handle-event sheet
                                        (make-instance 'window-repaint-event
                                                       :sheet sheet
                                                       :region (make-rectangle* 0 0 width height)))))))
