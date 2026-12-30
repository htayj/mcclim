(in-package "CLIM-USER")

(define-application-frame dialog-beside-command ()
  ((texts :initform '("One")))
  (:menu-bar nil)
  (:command-table (dialog-beside-command :inherit-from (climi::accept-values-pane)))
  (:panes (questions climi::accept-values-pane
                     :default-view +textual-dialog-view+
                     :display-time :command-loop
                     :display-function '(climi::accept-values-pane-displayer
                                         :displayer display-questions))
          (watcher :application :display-time :command-loop :display-function 'note-prompts)
          (interactor :interactor))
  (:layouts (default (vertically () (100 questions) (30 watcher) interactor)))
  (:geometry :width 500 :height 400))

(defun display-questions (frame stream)
  (with-slots (texts) frame
    (let ((text (accept 'string :stream stream :prompt "Title" :default (first texts)
                                :query-identifier 'title)))
      (unless (equal text (first texts))
        (push text texts)
        (gui-log:note "TITLE ~A" text)))))

(defun note-prompts (frame stream)
  "Every change of a question displays this pane too, after the questions."
  (declare (ignore stream))
  (let ((words '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (push (text-displayed-output-record-string record) words)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history (find-pane-named frame 'questions))))
    (when words
      (gui-log:note "PROMPT ~:[changed to ~{~A~^ ~}~;as before~]"
                    (find-if (lambda (word) (search "Title:" word)) words) (reverse words)))))

(define-dialog-beside-command-command (com-mark :name t) ((text 'string) (count 'integer))
  (gui-log:note "MARKED ~A ~D" text count))

(define-dialog-beside-command-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'dialog-beside-command))
(gui-log:note "DONE")
