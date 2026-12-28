(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(test locks.history-releases-deferred-finish
  (with-flush-frame (frame near far)
    (dolist (exit '(:return :throw))
      (catch 'leave
        (climi::with-stream-history-locked (near :test)
          (climi::with-stream-history-locked (near :inner)
            (draw-box near)
            (finish-output near))
          (is (pending-p near))
          (when (eq exit :throw) (throw 'leave nil))))
      (is (not (pending-p near))))))

(test locks.display-finishes-a-different-pane
  (with-flush-frame (frame near far)
    (climi::with-painting-later (far)
      (updating-output (near :unique-id 'other-pane)
        (draw-box far)
        (finish-output far)
        (is (pending-p far)))
      (is (not (pending-p far))))))

(test locks.deferred-force-is-not-a-finish
  (with-flush-frame (frame near far)
    (let ((finishes 0))
      (flet ((paint (function stream)
               (when (eq near stream) (incf finishes))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::seos-paint-now 'deferred-force #'paint)
        (unwind-protect
             (progn
               (climi::with-stream-history-locked (near :test)
                 (draw-box near)
                 (force-output near)
                 (is (pending-p near)))
               (is (not (pending-p near)))
               (is (zerop finishes))
               (climi::with-stream-history-locked (near :test)
                 (force-output near)
                 (finish-output near)
                 (force-output near))
               (is (= 1 finishes)))
          (sb-int:unencapsulate 'climi::seos-paint-now 'deferred-force))))))

(test locks.deferred-finish-continues-after-error
  (with-flush-frame (frame near far)
    (dolist (both-fail '(nil t))
      (let ((first (make-condition 'simple-error :format-control "First finish failed"))
            (second (make-condition 'simple-error :format-control "Second finish failed"))
            (panes '()))
        (flet ((paint (function stream)
                 (when (member stream (list near far))
                   (push stream panes)
                   (when (null (rest panes)) (error first))
                   (when both-fail (error second)))
                 (funcall function stream)))
          (sb-int:encapsulate 'climi::seos-paint-now 'deferred-error #'paint)
          (unwind-protect
               (let ((failure (handler-case
                                  (climi::with-stream-history-locked (near :test)
                                    (draw-box near)
                                    (draw-box far)
                                    (finish-output near)
                                    (finish-output far))
                                (error (condition) condition))))
                 (is (eq (if both-fail second first) failure))
                 (is (= 2 (length (remove-duplicates panes))))
                 (unless both-fail
                   (is (not (and (pending-p near) (pending-p far))))))
            (sb-int:unencapsulate 'climi::seos-paint-now 'deferred-error)))
        (finish-output near)
        (finish-output far)))))

(defvar *drawing-pane* nil)

(test locks.deferred-finish-keeps-the-drawing-restart
  (with-flush-frame (frame near far)
    (let ((failure (make-condition 'simple-error :format-control "Drawing failed"))
          (seen nil)
          (resumed nil))
      (flet ((paint (function stream)
               (when (eq stream near)
                 (let ((*drawing-pane* stream))
                   (restart-case (error failure)
                     (resume-drawing () (setf resumed t)))))
               (funcall function stream))
             (recover (condition)
               (when (eq condition failure)
                 (setf seen *drawing-pane*)
                 (let ((restart (find-restart 'resume-drawing condition)))
                   (if restart (invoke-restart restart) (throw 'missing nil))))))
        (sb-int:encapsulate 'climi::seos-paint-now 'drawing-restart #'paint)
        (unwind-protect
             (catch 'missing
               (handler-bind ((error #'recover))
                 (climi::with-stream-history-locked (near :test)
                   (draw-box near)
                   (finish-output near))))
          (sb-int:unencapsulate 'climi::seos-paint-now 'drawing-restart))
        (is (eq seen near))
        (is (and resumed (not (pending-p near))))))))

(test locks.deferred-finish-continues-after-throw
  (with-flush-frame (frame near far)
    (let ((calls 0))
      (flet ((paint (function stream)
               (when (and (member stream (list near far)) (= 1 (incf calls)))
                 (throw 'leave :left))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::seos-paint-now 'drawing-throw #'paint)
        (unwind-protect
             (is (eq :left
                     (catch 'leave
                       (climi::with-stream-history-locked (near :test)
                         (finish-output near)
                         (finish-output far)))))
          (sb-int:unencapsulate 'climi::seos-paint-now 'drawing-throw))
        (is (= 2 calls))))))

(test locks.redisplay-flushes-once-after-its-body
  "A body that is new in a redisplay ends with a flush before the changes are known."
  (with-flush-frame (frame near far)
    (dolist (request '(:nothing-else :force :finish :other-pane))
      (let* ((size 5)
             (paints '())
             (record (updating-output (near :unique-id request)
                       (draw-rectangle* near 0 0 size size)
                       (when (= size 9)
                         (updating-output (near :unique-id 'new-body)
                           (draw-rectangle* near 0 0 3 3)))
                       (ecase request
                         (:nothing-else)
                         (:force (force-output near))
                         (:finish (finish-output near))
                         (:other-pane (draw-box far) (finish-output far))))))
        (finish-output near)
        (flet ((paint (function sheet region)
                 (when (eq sheet near)
                   (push region paints))
                 (funcall function sheet region)))
          (sb-int:encapsulate 'climi::dispatch-repaint 'count-paints #'paint)
          (unwind-protect
               (progn
                 (setf size 9)
                 (redisplay record near)
                 (finish-output near))
            (sb-int:unencapsulate 'climi::dispatch-repaint 'count-paints)))
        (is (= 1 (length paints)) "~S painted ~S" request paints)
        (is (not (pending-p near)))
        (is (not (pending-p far)))))))
