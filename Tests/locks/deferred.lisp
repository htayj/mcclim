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
