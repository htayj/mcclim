(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.gadgets
  :in :mcclim.ledger)

(define-application-frame ledger-button-frame ()
  ()
  (:menu-bar nil)
  (:panes (plain :push-button :label "plain")
          (aligned :push-button :label "aligned" :align-x :right :align-y :top)
          (default-button :push-button :label "default" :show-as-default t))
  (:layouts (default (vertically () plain aligned default-button))))

(test ledger.gadget-label-alignment
  "The alignment a gadget is made with can be read, set and is used to draw."
  (with-ledger-frame (frame 'ledger-button-frame)
    (let ((plain (find-pane-named frame 'plain))
          (aligned (find-pane-named frame 'aligned)))
      (is (eq :center (gadget-label-align-x plain)))
      (is (eq :center (gadget-label-align-y plain)))
      (is (eq :right (gadget-label-align-x aligned)))
      (is (eq :top (gadget-label-align-y aligned)))
      (is (eq :left (setf (gadget-label-align-x aligned) :left)))
      (is (eq :bottom (setf (gadget-label-align-y aligned) :bottom)))
      (is (eq :left (climi::pane-align-x aligned)))
      (is (eq :bottom (climi::pane-align-y aligned))))))

(test ledger.labelled-gadget-initargs
  "Every labelled gadget class takes the alignment initargs."
  (dolist (class '(push-button toggle-button slider))
    (let ((gadget (make-instance class :label "a" :align-x :right :align-y :bottom)))
      (is (eq :right (gadget-label-align-x gadget)))
      (is (eq :bottom (gadget-label-align-y gadget))))))

(defvar *ledger-outlines* nil)

(defmethod medium-draw-rectangle* :before
    ((medium clim-null::null-medium) left top right bottom filled)
  (when (and (not filled) (listp *ledger-outlines*))
    (push (list (line-style-thickness (medium-line-style medium)) left top right bottom)
          *ledger-outlines*)))

(defun heavy-border-p (pane)
  (let ((*ledger-outlines* '()))
    (handle-repaint pane +everywhere+)
    (and (some (lambda (outline) (<= 2 (first outline))) *ledger-outlines*)
         t)))

(test ledger.push-button-show-as-default
  "A default button says so and is drawn with a heavy border."
  (is (eq t (push-button-show-as-default (make-instance 'push-button :show-as-default t))))
  (is (eq nil (push-button-show-as-default (make-instance 'push-button))))
  (with-ledger-frame (frame 'ledger-button-frame)
    (let ((plain (find-pane-named frame 'plain))
          (default (find-pane-named frame 'default-button)))
      (is (eq nil (push-button-show-as-default plain)))
      (is (eq t (push-button-show-as-default default)))
      (is (not (heavy-border-p plain)))
      (is (heavy-border-p default)))))

(test ledger.border-styles
  "Every style that is listed can be drawn, and a dashed border has gaps."
  (flet ((gaps (style)
           (let ((image (with-output-to-drawing-stream (stream :raster :pattern
                                                               :width 40 :height 40)
                          (climi::draw-bordered-rectangle* stream 0 0 40 40
                                                           :style style :border-width 4))))
             (flet ((color (x y)
                      (multiple-value-list (climi::color-rgba (climi::design-ink image x y)))))
               (loop with background = (color 20 20)
                     for x from 5 below 35
                     count (equal background (color x 2)))))))
    (dolist (style '(:inset :outset :groove :ridge :solid))
      (is (zerop (gaps style)) "~S has ~D gaps" style (gaps style)))
    (dolist (style '(:dotted :dashed))
      (is (< 0 (gaps style) 30) "~S has ~D gaps in 30 pixels" style (gaps style)))
    (finishes (gaps :double))))

(test ledger.border-color
  "A border has the given color, and its lit and shaded sides are lighter and darker."
  (flet ((sides (style)
           (let ((image (with-output-to-drawing-stream (stream :raster :pattern
                                                               :width 40 :height 40)
                          (climi::draw-bordered-rectangle* stream 0 0 40 40 :style style
                                                           :border-width 4 :color +blue+))))
             (flet ((color (x y)
                      (subseq (multiple-value-list
                               (climi::color-rgba (climi::design-ink image x y)))
                              0 3)))
               (list (color 20 1) (color 20 38))))))
    (is (every (lambda (color) (every #'= '(0 0 1) color)) (sides :solid)))
    (destructuring-bind (light dark) (sides :outset)
      (is (< (reduce #'+ dark) 1 (reduce #'+ light))))
    (is (equal (reverse (sides :outset)) (sides :inset)))))

(define-application-frame ledger-text-frame ()
  ()
  (:menu-bar nil)
  (:panes (field :text-field :value (format nil "one~%two"))
          (editor :text-editor :value (format nil "one~%two")))
  (:layouts (default (vertically () field editor))))

(test ledger.text-field-newlines
  "A text field keeps a text with a newline in one line, whichever way it comes in."
  (with-ledger-frame (frame 'ledger-text-frame)
    (let ((text (format nil "one~%two")))
      (loop for (name line-count) in '((field 1) (editor 2))
            for gadget = (find-pane-named frame name)
            for buffer = (climi::editor-buffer gadget)
            for height = (nth-value 1 (climi::edward-buffer-extent gadget))
            do (flet ((check (way)
                        (is (string= text (gadget-value gadget)) "~S by ~A" name way)
                        (is (= line-count (cluffer:line-count buffer)) "~S by ~A" name way)
                        (is (= height (nth-value 1 (climi::edward-buffer-extent gadget))))))
                 (check :value)
                 (setf (gadget-value gadget) text)
                 (check :setter)
                 (clime:publish-selection gadget :clipboard text 'string)
                 (clime:publish-selection gadget :primary text 'string)
                 (dolist (way '(climi::ie-paste climi::ie-yank-kill-ring
                                climi::ie-request-primary))
                   (setf (gadget-value gadget) "")
                   (funcall way gadget buffer nil 1)
                   (check way)))))))

(test ledger.text-field-newline-ends-a-word
  "In a text field a newline ends a word, as a space does."
  (with-ledger-frame (frame 'ledger-text-frame)
    (let* ((field (find-pane-named frame 'field))
           (buffer (climi::editor-buffer field)))
      (climi::ie-beginning-of-line field buffer nil 1)
      (climi::ie-delete-word field buffer nil 1)
      (is (string= (format nil "~%two") (gadget-value field)))
      (climi::ie-end-of-line field buffer nil 1)
      (climi::ie-erase-word field buffer nil 1)
      (is (string= (string #\Newline) (gadget-value field))))))
