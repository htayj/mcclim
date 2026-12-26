(defmacro pk-try (form)
  `(handler-case ,form
     (error (condition) (list :error (princ-to-string condition)))))

(defun pk-lines (frame stream &rest options)
  (declare (ignore frame options))
  (dotimes (i 9) (format stream "Line ~D~%" i)))

(define-application-frame pk-kinds () ()
  (:command-table (pk-kinds :inherit-from (accept-values-pane)))
  (:panes (title :title :display-string "A title")
          (menu :command-menu)
          (dialog :accept-values :display-function '(accept-values-pane-displayer :displayer pk-lines))
          (pdoc :pointer-documentation)
          (others :application))
  (:menu-bar nil)
  (:layouts (only (vertically () title menu dialog others pdoc))))

(define-application-frame pk-plain () ()
  (:command-table (pk-plain :inherit-from (accept-values-pane)))
  (:panes (dialog :accept-values :scroll-bars nil
                  :display-function '(accept-values-pane-displayer :displayer pk-lines))
          (others :application))
  (:menu-bar nil)
  (:layouts (only (vertically () dialog others))))

(define-pk-kinds-command (com-pk-one :menu "One") () nil)
(define-pk-kinds-command (com-pk-two :menu "Two") () nil)

(defun pk-constructor (kind)
  (let ((function (find-symbol "FIND-PANE-CLASS-CONSTRUCTOR" (symbol-package 'clim:draw-line))))
    (list kind (pk-try (if function
                           (let ((*print-circle* nil)) (prin1-to-string (funcall function kind)))
                           :no-function)))))

(defun pk-frame (name panes)
  (let ((frame (make-application-frame name :width 800 :height 600)))
    (unwind-protect
         (progn
           (enable-frame frame)
           (redisplay-frame-panes frame :force-p t)
           (cons name
                 (loop for each in panes
                       for pane = (get-frame-pane frame each)
                       collect (list each
                                     :asks (pk-try (multiple-value-list
                                                    (space-requirement-components
                                                     (compose-space pane))))
                                     :size (pk-try (multiple-value-list
                                                    (bounding-rectangle-size pane)))
                                     :parent (pk-try (class-name (class-of (sheet-parent pane))))))))
      (pk-try (disable-frame frame)))))

(list :constructors (mapcar #'pk-constructor '(:title :command-menu :accept-values :pointer-documentation
                                               :interactor :application))
      :kinds (pk-try (pk-frame 'pk-kinds '(title menu dialog pdoc others)))
      :plain (pk-try (pk-frame 'pk-plain '(dialog others))))
