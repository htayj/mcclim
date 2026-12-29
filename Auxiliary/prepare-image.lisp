(in-package #:clim-internals)

(defun display-sample-table (frame pane)
  (declare (ignore frame))
  (formatting-table (pane :x-spacing 8)
    (dotimes (row 2)
      (formatting-row (pane)
        (dotimes (column 2)
          (formatting-cell (pane)
            (format pane "~D, ~D" row column)))))))

(defun display-sample-frame (frame)
  (redisplay-frame-panes frame)
  (repaint-sheet (frame-top-level-sheet frame) +everywhere+))

(define-application-frame sample-frame () ()
  (:command-table nil)
  (:command-definer nil)
  (:panes (table :application :scroll-bars :vertical :display-function 'display-sample-table)
          (button :push-button :label "Button")
          (toggle :toggle-button :label "Toggle")
          (slider :slider :min-value 0 :max-value 10 :value 3 :orientation :horizontal)
          (field :text-field :value "Text"))
  (:layouts (default (vertically () table (horizontally () button toggle) slider field)))
  (:geometry :width 400 :height 300)
  (:top-level (display-sample-frame)))

(defun prepare-null-frame ()
  (let ((*all-ports* nil)
        (*default-server-path* '(:null))
        (*default-frame-manager* nil)
        (clim-sys:*multiprocessing-p* nil))
    (with-port (port :null)
      (let ((commands (make-command-table nil :menu '(("Button" :action values)))))
        (dotimes (i 2)
          (run-frame-top-level (make-application-frame 'sample-frame :command-table commands)
                               :port port))))))

(defun display-sample-text (frame pane)
  (declare (ignore frame))
  (write-line "A line of text" pane))

(define-application-frame sample-window () ()
  (:command-definer nil)
  (:menu-bar nil)
  (:panes (a :application :display-function 'display-sample-text)
          (b :application :display-function 'display-sample-text)
          (c :application :display-function 'display-sample-text)
          (d :application :display-function 'display-sample-text)
          (input :interactor))
  (:layouts (default (vertically () (horizontally () a b) (horizontally () c d) input)))
  (:geometry :width 800 :height 600))

(define-application-frame other-sample-window () ()
  (:command-definer nil)
  (:menu-bar nil)
  (:panes (text :application :display-function 'display-sample-text)
          (input :interactor))
  (:layouts (default (vertically () text input)))
  (:geometry :width 400 :height 300))

(defvar *preparation-timeout* 30)

(defvar *pointer-timeout* 1)

(defun wait-for-pointer (test)
  "Some window systems do not let a program move the pointer, so do not insist on it."
  (loop repeat (* 100 *pointer-timeout*)
        until (funcall test)
        do (sleep 1/100)))

(defun visit-with-pointer (frame continuation)
  "Move the pointer into FRAME and back to its place, and call CONTINUATION when that is handled."
  (let* ((top (frame-top-level-sheet frame))
         (sheet (or (frame-standard-output frame) top))
         (graft (graft top))
         (pointer (port-pointer (port top))))
    (flet ((then (thunk)
             (queue-event top (make-instance 'lambda-event :sheet top :thunk thunk))))
      (multiple-value-bind (old-x old-y) (sheet-pointer-position graft pointer)
        (multiple-value-bind (x y)
            (bounding-rectangle-center* (or (pane-viewport-region sheet) (sheet-region sheet)))
          (set-sheet-pointer-position sheet pointer x y))
        (wait-for-pointer (lambda () (eq (pointer-sheet pointer) sheet)))
        (then (lambda ()
                ;; A reader does this for the place that the pointer has when it starts to wait.
                (highlight-applicable-presentation frame sheet *input-context*)
                (when old-x
                  (set-sheet-pointer-position graft pointer old-x old-y)
                  (wait-for-pointer (lambda () (not (eq (pointer-sheet pointer) sheet)))))
                (then continuation)))))))

(defun run-preparation-frame (class port notify)
  (let* ((*default-frame-manager* nil)
         (*default-server-path* (port-server-path port))
         (manager (find-frame-manager :port port))
         (frame (make-application-frame class :frame-manager manager))
         (sheet (frame-top-level-sheet frame)))
    ;; The default top level redisplays the panes and starts reading input
    ;; before handling this event. Do not guess how long painting will take.
    (queue-event sheet (make-instance 'lambda-event :sheet sheet :thunk
                                      (lambda () (visit-with-pointer frame notify))))
    (run-frame-top-level frame :port port)))

(defun prepare-window (class port firstp)
  (let ((ready (sb-thread:make-semaphore))
        (process nil)
        (handled nil))
    (labels ((notify ()
               (setf handled t)
               (sb-thread:signal-semaphore ready))
             (run ()
               (unwind-protect
                    (handler-case (progn (run-preparation-frame class port #'notify) nil)
                      (error (condition) condition))
                 (sb-thread:signal-semaphore ready))))
      (unwind-protect
           (progn
             (when firstp (prepare-null-frame))
             (setf process (make-process #'run :name "Prepare window"))
             (unless (sb-thread:wait-on-semaphore ready :timeout *preparation-timeout*)
               (error "Timed out waiting for ~S to handle an event." class)))
        (unwind-protect (destroy-port port)
          (when process
            (multiple-value-bind (failure reason)
                (sb-thread:join-thread process :timeout *preparation-timeout* :default nil)
              (when reason
                (error "Could not join the process for ~S (~A). Do not save this image." class reason))
              (when failure (error failure))))))
      (unless handled
        (error "~S exited without handling the preparation event." class)))))

(defun preparation-port (path)
  ;; SDL may silently select an offscreen driver in a headless build.
  #+linux
  (when (and (eq (first path) :sdl2)
             (not (or (uiop:getenvp "DISPLAY") (uiop:getenvp "WAYLAND_DISPLAY"))))
    (error "Cannot open an SDL2 window without a display."))
  (handler-case (find-port :server-path path)
    (error (condition) (error "Cannot open the display for ~S: ~A" path condition))))

(defun clime::prepare-for-save (&key server-path frame-class)
  "Exercise common CLIM operations on a private null port before saving an image.
With SERVER-PATH, also open two sample windows on the display, run their command loops and visit
them with the pointer. FRAME-CLASS can name a frame class or a list of classes to do the same with.
Run before starting any other work, with no open ports."
  (cond (server-path
         (let ((path (alexandria:ensure-list server-path)))
           (unless (member (first path) '(:clx-ttf :sdl2))
             (error "Use :CLX-TTF or :SDL2 to prepare a window."))
           (when *all-ports* (error "Close all open ports before preparing a window."))
           (unless *multiprocessing-p* (error "Preparing a window requires multiprocessing."))
           ;; A generic function that meets a second class of port or frame makes a cache for
           ;; more classes then, and fills it at the next call. So two samples open before the
           ;; program does, and the program itself has to open only once.
           (loop for class in (list* 'sample-window 'other-sample-window
                                     (alexandria:ensure-list frame-class))
                 for firstp = t then nil
                 do (prepare-window class (preparation-port path) firstp)
                    (when *all-ports* (error "~S left open ports. Do not save this image." class)))))
        (frame-class (error "Supply :SERVER-PATH when preparing a frame class."))
        (t (prepare-null-frame)))
  (values))

(export 'clime::prepare-for-save :clime)
