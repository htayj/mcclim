;;; Prints what each backend provides and returns, as lines of fields separated by tabs.
;;; A line starts with METHODS (which generic functions a backend has methods for) or with
;;; VALUE (what a call returns on a port of that backend).

(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(handler-bind ((warning #'muffle-warning))
  (dolist (system '("mcclim" "mcclim-sdl2" "mcclim-raster-image" "clim-pdf" "clim-postscript"
                    "mcclim-svg"))
    (asdf:load-system system)))
(assert-loaded-from-checkout)

(when (equal (uiop:getenv "CONFORMANCE_STAGE") "build")
  (end-run t))

(defpackage "CONFORMANCE-PROBE"
  (:use "CLIM-LISP" "CLIM"))
(in-package "CONFORMANCE-PROBE")

(defparameter *groups*
  '(("clx" "CLIM-CLX" "CLIM-XCOMMON")
    ("clx-fb" "CLIM-CLX-FB")
    ("sdl2" "MCCLIM-SDL2")
    ("null" "MCCLIM-NULL")
    ("raster" "MCCLIM-RASTER-IMAGE")
    ("ps" "CLIM-POSTSCRIPT")
    ("pdf" "CLIM-PDF")
    ("svg" "MCCLIM-SVG")
    ("render" "MCCLIM-RENDER")
    ("ttf" "MCCLIM-TRUETYPE")
    ("ps-font" "CLIM-POSTSCRIPT-FONT")))

(defparameter *backends* '("clx" "clx-fb" "sdl2" "null" "raster" "ps" "pdf" "svg"))

(defparameter *server-keywords*
  '((:clx . "clx") (:x11 . "clx") (:clx-ttf . "clx") (:clx-ff . "clx") (:clx-fb . "clx-fb")
    (:sdl2 . "sdl2") (:sdl2-base . "sdl2") (:sdl2-soft . "sdl2") (:null . "null")
    (:raster . "raster") (:ps . "ps") (:pdf . "pdf") (:svg . "svg")))

(defun group-packages (group)
  (remove nil (mapcar #'find-package (rest (assoc group *groups* :test #'string=)))))

(defun package-group (package)
  (first (find-if (lambda (group) (member package (group-packages (first group)))) *groups*)))

(defun class-group (class)
  (let ((name (class-name class)))
    (and (symbolp name) (symbol-package name) (package-group (symbol-package name)))))

(defun superclasses (class)
  (let ((seen '()))
    (labels ((visit (class)
               (unless (member class seen)
                 (push class seen)
                 (mapc #'visit (c2mop:class-direct-superclasses class)))))
      (visit class))
    seen))

(defvar *group-classes* (make-hash-table :test #'equal))

(defun group-classes (group)
  "The classes of GROUP and all their superclasses."
  (or (gethash group *group-classes*)
      (setf (gethash group *group-classes*)
            (let ((classes '()))
              (dolist (package (group-packages group))
                (do-symbols (symbol package)
                  (when (eq (symbol-package symbol) package)
                    (let ((class (find-class symbol nil)))
                      (when (typep class 'standard-class)
                        (setf classes (union classes (superclasses class))))))))
              classes))))

(defun method-origin (method backend)
  "How METHOD applies to BACKEND: \"own\", the group it is inherited from, \"core\" or NIL."
  (let ((origins '()))
    (dolist (specializer (c2mop:method-specializers method))
      (cond ((typep specializer 'c2mop:eql-specializer)
             (let ((entry (assoc (c2mop:eql-specializer-object specializer) *server-keywords*)))
               (when entry
                 (push (if (string= (cdr entry) backend) "own" :other) origins))))
            (t
             (let ((group (class-group specializer)))
               (cond ((null group))
                     ((string= group backend) (push "own" origins))
                     ((member specializer (group-classes backend)) (push group origins))
                     (t (push :other origins)))))))
    (cond ((member :other origins) nil)
          ((member "own" origins :test #'equal) "own")
          (origins (first origins))
          (t "core"))))

(defun function-cell (function backend)
  (let ((origins (remove nil (mapcar (lambda (method) (method-origin method backend))
                                     (c2mop:generic-function-methods function)))))
    (cond ((member "own" origins :test #'equal) "own")
          ((remove "core" origins :test #'equal)
           (format nil "~{~A~^+~}"
                   (sort (remove-duplicates (remove "core" origins :test #'equal)
                                            :test #'equal)
                         #'string<)))
          (origins "core")
          (t "-"))))

(defun fields (fields)
  (format t (format nil "~~{~~A~~^~C~~}~~%" #\Tab) fields)
  (finish-output))

(defun function-name-symbol (name)
  (if (consp name) (second name) name))

(defun exported-from (symbol)
  (loop for name in '("CLIM" "CLIM-BACKEND" "CLIM-EXTENSIONS" "CLIM-SILICA" "CLIM-SYS")
        for package = (find-package name)
        when (and package
                  (multiple-value-bind (found status) (find-symbol (symbol-name symbol) package)
                    (and (eq found symbol) (eq status :external))))
          collect name))

(defun contract-functions ()
  (let ((functions '()))
    (flet ((note (name)
             (when (and (fboundp name) (typep (fdefinition name) 'generic-function))
               (pushnew (fdefinition name) functions))))
      (do-all-symbols (symbol)
        (note symbol)
        (note `(setf ,symbol))))
    (remove-if-not
     (lambda (function)
       (let* ((symbol (function-name-symbol (c2mop:generic-function-name function)))
              (package (symbol-package symbol)))
         (and package
              (not (eq package (find-package "COMMON-LISP")))
              (not (eq package (find-package "SB-PCL")))
              (not (package-group package))
              (some (lambda (backend)
                      (let ((cell (function-cell function backend)))
                        (not (member cell '("core" "-") :test #'string=))))
                    *backends*))))
     functions)))

(defun print-methods ()
  (fields (list* "METHODS" "name" "package" "exported" "arguments" *backends*))
  (dolist (function (sort (contract-functions) #'string<
                          :key (lambda (function)
                                 (let ((name (c2mop:generic-function-name function)))
                                   (format nil "~A~@[ setf~]"
                                           (function-name-symbol name) (consp name))))))
    (let* ((name (c2mop:generic-function-name function))
           (symbol (function-name-symbol name)))
      (fields (list* "METHODS"
                     (format nil "~(~S~)" name)
                     (string-downcase (package-name (symbol-package symbol)))
                     (format nil "~(~{~A~^,~}~)" (exported-from symbol))
                     (format nil "~(~A~)" (c2mop:generic-function-lambda-list function))
                     (mapcar (lambda (backend) (function-cell function backend))
                             *backends*))))))

;;; What the calls return

(defvar *backend*)

(defun value (key &rest values)
  (fields (list "VALUE" *backend* key
                (format nil "~{~A~^ ~}"
                        (mapcar (lambda (value)
                                  (typecase value
                                    (float (format nil "~,3F" value))
                                    (ratio (format nil "~,3F" (float value)))
                                    (string value)
                                    (t (string-downcase (princ-to-string value)))))
                                values)))))

(defmacro probe (key &body body)
  `(handler-case (multiple-value-call #'value ,key (progn ,@body))
     (error (condition)
       (value ,key "ERROR" (type-of condition)
              (substitute #\Space #\Newline (princ-to-string condition))))))

(defun class-of-name (object)
  (and object (class-name (class-of object))))

(defun probe-port (port)
  (probe "port class" (class-of-name port))
  (probe "port type" (climi::port-type port))
  (probe "event process" (not (null (climi::port-event-process port))))
  (probe "port lock held by nobody" (not (sb-thread:holding-mutex-p (climi::port-lock port))))
  (probe "modifier state" (climi::port-modifier-state port))
  (probe "frame manager" (class-of-name (find-frame-manager :port port)))
  (let ((pointer (port-pointer port)))
    (probe "pointer class" (class-of-name pointer))
    (when pointer
      (probe "pointer screen position" (climb:pointer-screen-position pointer))
      (probe "pointer button state" (pointer-button-state pointer))))
  (probe "font families" (length (clime:port-all-font-families port)))
  (probe "focus" (port-keyboard-input-focus port))
  (let ((graft (find-graft :port port)))
    (probe "graft class" (class-of-name graft))
    (probe "graft orientation, units" (values (graft-orientation graft) (graft-units graft)))
    (probe "graft mirror" (class-of-name (sheet-direct-mirror graft)))
    (dolist (units '(:device :inches :millimeters :screen-sized))
      (probe (format nil "graft size in ~(~A~)" units)
        (values (graft-width graft :units units) (graft-height graft :units units))))
    (probe "graft region" (bounding-rectangle* (sheet-region graft)))))

(defun probe-medium (medium)
  (probe "medium class" (class-of-name medium))
  (probe "medium drawable" (class-of-name (medium-drawable medium)))
  (let ((style (medium-text-style medium)))
    (probe "text style mapping" (type-of (text-style-mapping (port medium) style)))
    (probe "text size of Hello, world" (text-size medium "Hello, world" :text-style style))
    (probe "text size of two lines" (text-size medium (format nil "ab~%c") :text-style style))
    (probe "text bounding rectangle"
      (climb:text-bounding-rectangle* medium "Hello, world" :text-style style))
    (probe "ascent, descent, height, width"
      (values (text-style-ascent style medium) (text-style-descent style medium)
              (text-style-height style medium) (text-style-width style medium)))
    (probe "fixed width of :fix"
      (text-style-fixed-width-p (make-text-style :fix :roman :normal) medium))
    (probe "character width of m" (climb:text-style-character-width style medium #\m)))
  (probe "miter limit" (clime:medium-miter-limit medium))
  (probe "copy functions" (climi::copy-functions-supported-p medium))
  (probe "buffering output" (medium-buffering-output-p medium))
  (probe "contrasting inks, dash patterns"
    (values (contrasting-inks-limit (port medium))
            (contrasting-dash-pattern-limit (port medium))))
  (probe "pixmap"
    (let ((pixmap (allocate-pixmap medium 10 7)))
      (multiple-value-prog1
          (values (class-of-name pixmap) (pixmap-width pixmap) (pixmap-height pixmap)
                  (pixmap-depth pixmap))
        (deallocate-pixmap pixmap))))
  (probe "copy to pixmap and back"
    (let ((pixmap (copy-to-pixmap medium 0 0 10 10)))
      (copy-from-pixmap pixmap 0 0 10 10 medium 20 20)
      (deallocate-pixmap pixmap)
      "done")))

(defun count-red (pixel width height)
  "The number of red pixels in the rectangle from 0 0. PIXEL returns 24 bits of color."
  (loop for y below height
        sum (loop for x below width
                  count (= #xff0000 (funcall pixel x y)))))

(defun read-back (sheet width height)
  "Count the red pixels of the mirror of SHEET, by the way its backend allows."
  (let ((mirror (sheet-mirror sheet)))
    (cond ((typep mirror 'mcclim-render::image-mirror-mixin)
           (let ((array (clime:pattern-array (mcclim-render:image-mirror-image mirror))))
             (values (count-red (lambda (x y) (ldb (byte 24 0) (aref array y x)))
                                (min width (array-dimension array 1))
                                (min height (array-dimension array 0)))
                     "image of the mirror")))
          ((typep mirror 'clim-clx::clx-window)
           (let* ((image (xlib:get-image (clim-clx::window mirror) :x 0 :y 0
                                                                   :width width :height height
                                                                   :format :z-pixmap))
                  (array (xlib:image-z-pixarray image)))
             (values (count-red (lambda (x y) (ldb (byte 24 0) (aref array y x))) width height)
                     "GetImage of the window")))
          (t
           (values "no way" (class-of-name mirror))))))

(define-application-frame probe-frame ()
  ()
  (:menu-bar nil)
  (:panes (out :application :width 200 :height 100 :scroll-bars nil :borders nil)
          (button :push-button :label "B"))
  (:layouts (default (vertically () out button))))

(defun sheet-count (sheet predicate)
  (let ((count 0))
    (climi::map-over-sheets (lambda (sheet) (when (funcall predicate sheet) (incf count))) sheet)
    count))

(defun probe-window-backend (server-path)
  (let ((port (find-port :server-path server-path)))
    (unwind-protect
         (progn
           (probe-port port)
           (let* ((manager (find-frame-manager :port port))
                  (frame (make-application-frame 'probe-frame :frame-manager manager)))
             (unwind-protect
                  (progn
                    (enable-frame frame)
                    (let* ((window (frame-top-level-sheet frame))
                           (pane (find-pane-named frame 'out)))
                      (probe "window class" (class-of-name window))
                      (probe "sheets, with a mirror of their own"
                        (values (sheet-count window (constantly t))
                                (sheet-count window #'sheet-direct-mirror)))
                      (probe "mirror class" (class-of-name (sheet-direct-mirror window)))
                      (probe "button class" (class-of-name (find-pane-named frame 'button)))
                      (probe "window region" (bounding-rectangle* (sheet-region window)))
                      (probe "window position in the graft"
                        (transform-position (sheet-transformation window) 0 0))
                      (probe "pane native transformation"
                        (transform-position (sheet-native-transformation pane) 0 0))
                      (probe "mirror geometry"
                        (bounding-rectangle* (climi::sheet-mirror-geometry window)))
                      (sleep 1)
                      (with-output-recording-options (pane :record nil)
                        (with-sheet-medium (medium pane)
                          (probe-medium medium)))
                      (probe "red pixels of a square of 10 by 10 at 0.5"
                        (with-bounding-rectangle* (:width width :height height) window
                          (draw-rectangle* window 0 0 width height :ink +white+)
                          (draw-rectangle* window 0.5 0.5 10.5 10.5 :ink +red+)
                          (medium-finish-output (sheet-medium window))
                          (sleep 1/2)
                          (read-back window (floor width) (floor height))))
                      (probe "move pixels of the window"
                        (climb:move-mirror-pixels port window 0 0 10 10 20 20))
                      (probe "grab, ungrab"
                        (let ((pointer (port-pointer port)))
                          (values (not (null (climb:port-grab-pointer port pointer window)))
                                  (climi::port-grabbed-sheet port)
                                  (progn (climb:port-ungrab-pointer port pointer window)
                                         (climi::port-grabbed-sheet port)))))
                      (probe "pointer position set to 30 40 in the window"
                        (let ((pointer (port-pointer port)))
                          (setf (climi::pointer-sheet pointer) window
                                (pointer-position pointer) (values 30 40))
                          (sleep 1/2)
                          (pointer-position pointer)))
                      (probe "publish and request the clipboard"
                        (progn
                          (clime:publish-selection pane :clipboard "text" '(:string))
                          (clime:request-selection pane :clipboard :string :timeout 2)))
                      (probe "raise" (progn (raise-frame frame) "done"))
                      (probe "bury" (progn (bury-frame frame) "done"))
                      (probe "new title"
                        (progn (setf (frame-pretty-name frame) "Probe") "done"))
                      (probe "shrink" (progn (shrink-frame frame) (sleep 1/2) (frame-state frame)))
                      (probe "enable after shrink"
                        (progn (enable-frame frame) (sleep 1/2) (frame-state frame)))))
               (ignore-errors (destroy-frame frame)))))
      (probe "destroy port" (progn (destroy-port port) "done")))))

(defun probe-document-backend (keyword type)
  (uiop:with-temporary-file (:pathname file :type type)
    (climb:with-output-to-drawing-stream (stream keyword file)
      (probe-port (port stream))
      (probe "stream class" (class-of-name stream))
      (probe "sheets, with a mirror of their own"
        (let ((top (climi::graft* stream)))
          (values (sheet-count top (constantly t))
                  (sheet-count top (lambda (sheet)
                                     (and (not (climi::graftp sheet))
                                          (sheet-direct-mirror sheet)))))))
      (probe "stream native transformation"
        (transform-position (sheet-native-transformation stream) 0 0))
      (with-output-recording-options (stream :record nil)
        (with-sheet-medium (medium stream)
          (probe-medium medium)))
      (probe "draws" (progn (draw-rectangle* stream 0.5 0.5 10.5 10.5 :ink +red+)
                            (draw-text* stream "Hello" 20 20)
                            "done")))
    (probe "bytes written" (with-open-file (in file :element-type '(unsigned-byte 8))
                             (file-length in)))))

(defun probe-raster ()
  (probe "red pixels of a square of 10 by 10 at 0.5"
    (let* ((image (climb:with-output-to-drawing-stream (stream :raster :pattern :width 40 :height 30)
                    (probe-port (port stream))
                    (probe "stream class" (class-of-name stream))
                    (probe "sheets, with a mirror of their own"
                      (let ((top (climi::graft* stream)))
                        (values (sheet-count top (constantly t))
                                (sheet-count top (lambda (sheet)
                                                   (and (not (climi::graftp sheet))
                                                        (sheet-direct-mirror sheet)))))))
                    (probe "mirror class" (class-of-name (sheet-mirror stream)))
                    (with-sheet-medium (medium stream)
                      (probe-medium medium))
                    (draw-rectangle* stream 0.5 0.5 10.5 10.5 :ink +red+)))
           (array (clime:pattern-array image)))
      (values (count-red (lambda (x y) (ldb (byte 24 0) (aref array y x))) 40 30)
              "returned pattern"))))

(defmacro with-backend ((name) &body body)
  `(let ((*backend* ,name))
     (handler-case (progn ,@body)
       (error (condition)
         (value "BACKEND" "ERROR" (type-of condition)
                (substitute #\Space #\Newline (princ-to-string condition)))))))

(print-methods)
(with-backend ("null")
  (probe "process-next-event with a timeout of 0.3 s"
    (let* ((port (find-port :server-path '(:null)))
           (start (get-internal-real-time)))
      (multiple-value-call #'values
        (process-next-event port :timeout 0.3)
        (/ (- (get-internal-real-time) start) internal-time-units-per-second 1.0))))
  (probe-window-backend '(:null)))
(with-backend ("raster") (probe-raster))
(with-backend ("ps") (probe-document-backend :ps "ps"))
(with-backend ("pdf") (probe-document-backend :pdf "pdf"))
(with-backend ("svg") (probe-document-backend :svg "svg"))
(with-backend ("clx") (probe-window-backend '(:clx-ttf)))
(with-backend ("clx-fb") (probe-window-backend '(:clx-fb)))
(with-backend ("sdl2") (probe-window-backend '(:sdl2)))
(fork-scripts::end-run t)
