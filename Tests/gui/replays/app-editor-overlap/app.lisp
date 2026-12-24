(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(define-application-frame editor-overlap () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 600 :height 400))

(defun find-text (string pane)
  "The record of the last text in PANE that is equal to STRING."
  (let ((found nil))
    (labels ((visit (record)
               (cond ((not (typep record 'climi::draw-text-output-record))
                      (map-over-output-records #'visit record))
                     ((string= (slot-value record 'climi::string) string)
                      (setf found record)))))
      (visit (stream-output-history pane)))
    found))

(defun note-overlap (frame)
  "Log once whether the editor of the dialog covers its exit box."
  (loop for pane = (find-pane-named frame 'interactor nil)
        for button = (ignore-errors (find-text "OK" pane))
        for editor = (and pane
                          (find-if (lambda (sheet) (typep sheet 'pane)) (sheet-children pane)))
        until (and button editor)
        do (sleep .05))
  (sleep .5)
  (let* ((pane (find-pane-named frame 'interactor))
         (editor (find-if (lambda (sheet) (typep sheet 'pane)) (sheet-children pane))))
    (format *log* "~&EDITOR ~:[CLEAR OF~;COVERS~] THE EXIT BOX~%"
            (region-intersects-region-p
             (bounding-rectangle (find-text "OK" pane))
             (transform-region (sheet-transformation editor) (sheet-region editor))))
    (finish-output *log*)))

(define-editor-overlap-command (com-write :name t) ()
  (accepting-values ()
    (accept 'string :prompt nil :view +text-editor-view+ :query-identifier :body)
    (fresh-line)))

(define-editor-overlap-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'editor-overlap)))
  (clim-sys:make-process (lambda () (note-overlap frame)))
  (run-frame-top-level frame))
