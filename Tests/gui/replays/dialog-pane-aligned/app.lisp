(in-package "CLIM-USER")

(define-application-frame aligned-panes () ()
  (:command-table (aligned-panes :inherit-from (climi::accept-values-pane)))
  (:menu-bar nil)
  (:panes (right :accept-values :scroll-bars nil :width :compute :height :compute
                 :max-width :compute :max-height :compute
                 :display-function '(climi::accept-values-pane-displayer
                                     :align-prompts t :displayer display-options))
          (left :accept-values :scroll-bars nil :width :compute :height :compute
                :display-function '(climi::accept-values-pane-displayer
                                    :align-prompts :left :displayer display-options))
          (command :interactor))
  (:layouts (default (vertically () left (+fill+ (horizontally () (+fill+ command) right)))))
  (:geometry :width 900 :height 400))

(defun display-options (frame stream)
  (declare (ignore frame))
  (gui-log:note
   "VALUES ~S"
   (list (accept '(member :function :class :package :filesystem :lisp-object)
                 :stream stream :prompt "Browser type" :default :function
                 :view '(radio-box-view :columns 2))
         (accept 'integer :stream stream :prompt "Depth" :default 1)
         (accept 'string :stream stream :prompt "Name" :default "one" :view +text-field-view+))))

(defun prompt-edges (query)
  "The left and the right edge of the prompt, which is the first text in the record of QUERY."
  (labels ((visit (record)
             (if (typep record 'climi::draw-text-output-record)
                 (with-bounding-rectangle* (x1 nil x2 nil) record
                   (return-from prompt-edges (list (round x1) (round x2))))
                 (map-over-output-records #'visit record))))
    (visit (climi::query-record query))))

(define-aligned-panes-command (com-report :name t) ()
  (dolist (name '(left right))
    (gui-log:note "EDGES ~A ~{~D~^ ~}" name
                  (loop for prompt in '("Browser type" "Depth" "Name")
                        append (prompt-edges
                                (climi::find-av-query prompt (find-pane-named *application-frame* name))))))
  (gui-log:note "INTERACTOR ~D"
                (round (bounding-rectangle-width
                        (climi::pane-viewport (find-pane-named *application-frame* 'command))))))

(define-aligned-panes-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'aligned-panes))
