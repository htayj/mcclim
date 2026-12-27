(in-package "CLIM-USER")

(defclass own-pane (application-pane) ())

(define-application-frame command-loop-panes ()
  ((rows :initform 3 :accessor rows)
   (name :initform "one" :accessor name)
   (jump :initform nil :accessor jump)
   (shown :initform 0 :accessor shown))
  (:menu-bar nil)
  (:panes
   (lines :application :display-function 'display-lines :incremental-redisplay t
                       :display-time :command-loop :scroll-bars nil
                       :end-of-page-action :scroll)
   (own (make-pane 'own-pane :name 'own :display-function 'display-lines
                             :incremental-redisplay t :display-time :command-loop))
   (log :application :display-function 'display-more :display-time :no-clear
                     :scroll-bars nil :end-of-page-action :scroll)
   (fields :accept-values :scroll-bars nil
                          :display-function '(clime:accept-values-pane-displayer
                                              :displayer display-fields)))
  (:layouts (default (horizontally (:width 920 :height 300)
                       (200 (scrolling (:scroll-bars :vertical) lines))
                       (200 (scrolling (:scroll-bars :vertical) own))
                       (200 (scrolling (:scroll-bars :vertical) log))
                       (320 (scrolling (:scroll-bars :vertical) fields)))))
  (:geometry :left 0 :top 0 :width 920 :height 300)
  (:top-level (show-steps)))

(defmethod handle-repaint :after ((pane own-pane) region)
  (declare (ignore region))
  (with-output-recording-options (pane :record nil :draw t)
    (draw-rectangle* pane 100 0 (+ 102 (* 3 (rows (pane-frame pane)))) 200 :ink +dark-green+)))

(defun display-lines (frame pane)
  (dotimes (row (rows frame))
    (updating-output (pane :unique-id row :cache-value (list row (name frame))
                           :cache-test #'equal)
      (format pane "~D ~A~%" row (name frame))))
  (when (jump frame)
    (with-output-recording-options (pane :draw t)
      (scroll-extent pane 0 (jump frame)))
    (gui-log:note "~A scrolled to ~D" (pane-name pane)
                  (round (bounding-rectangle-min-y (pane-viewport-region pane)))))
  (updating-output (pane :unique-id :last :cache-value (rows frame))
    (format pane "~D rows" (rows frame))))

(defun display-more (frame pane)
  "More lines at the end for each command. From the third step on they scroll the pane."
  (loop repeat 6
        do (format pane "line ~D~%" (incf (shown frame)))))

(defvar *paints* 0 "Of the pane LOG, since the last step.")

(defmethod handle-repaint :before ((pane climi::clim-stream-pane) region)
  (declare (ignore region))
  (when (eq (pane-name pane) 'log)
    (incf *paints*)))

(defvar *copies* 0 "Of pixels of the window, since the last step.")

(defmethod climb:move-mirror-pixels :around ((port climi::basic-port) sheet x1 y1 x2 y2 dx dy)
  (declare (ignore sheet x1 y1 x2 y2 dx dy))
  (let ((copied (call-next-method)))
    (when copied
      (incf *copies*))
    copied))

(defun display-fields (frame pane)
  (dotimes (row (min 4 (rows frame)))
    (accept 'integer :stream pane :prompt (format nil "Field ~D" row) :default row
                     :query-identifier row)
    (fresh-line pane))
  (format pane "~D rows~%" (rows frame)))

(defparameter *steps*
  '((:rows 4) (:rows 40) (:jump 0) (:jump 250) (:name "two") (:rows 2) (:rows 2) (:force)))

(defun repaint-whole (frame)
  (dispatch-repaint (frame-top-level-sheet frame) +everywhere+)
  (finish-output (find-pane-named frame 'lines)))

(defun wait-for-key (frame)
  (loop until (eql (read-gesture :stream (find-pane-named frame 'lines)) #\Space)))

(defun show-steps (frame)
  (redisplay-frame-panes frame :force-p t)
  (let ((painted-by-stream-methods-p #'climi::painted-by-stream-methods-p))
    (dolist (state '(:sound :trusts-own-panes))
      (when (eq state :trusts-own-panes)
        (setf (fdefinition 'climi::painted-by-stream-methods-p) (constantly t)))
      (loop for (kind value) in *steps*
            for step from 0
            do (ecase kind
                 (:rows (setf (rows frame) value))
                 (:name (setf (name frame) value))
                 (:jump (setf (jump frame) value))
                 (:force))
               ;; This redisplays all panes of the frame too.
               (climi::accept-values-resynchronize (find-pane-named frame 'fields))
               (setf *paints* 0 *copies* 0)
               (redisplay-frame-panes frame :force-p (eq kind :force))
               (setf (jump frame) nil)
               (finish-output (find-pane-named frame 'lines))
               (gui-log:note "The log begins at ~D and was painted ~D times, copies ~D"
                             (round (bounding-rectangle-min-y
                                     (pane-viewport-region (find-pane-named frame 'log))))
                             *paints* *copies*)
               (gui-log:note "~(~A~)-~D changed" state step)
               (assert (= *paints* 1) () "The log was painted ~D times" *paints*)
               (wait-for-key frame)
               (repaint-whole frame)
               (gui-log:note "~(~A~)-~D repainted" state step)
               (wait-for-key frame)))
    (setf (fdefinition 'climi::painted-by-stream-methods-p) painted-by-stream-methods-p)))

(run-frame-top-level (make-application-frame 'command-loop-panes))
