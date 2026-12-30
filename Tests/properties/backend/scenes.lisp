(cl:in-package #:clim-properties)

;;; A scene is drawn on a pixmap of the subject and compared with the model of drawing/oracle.lisp,
;;; which says of each pixel that it has a certain color or that it is at an edge.

(defun backend-scene-image (draw)
  "What DRAW draws on the medium of a white pixmap, as an image without transparent pixels."
  (let ((*backend-picture-width* +canvas-size+)
        (*backend-picture-height* +canvas-size+)
        (pixels (make-array (list +canvas-size+ +canvas-size+)
                            :element-type '(unsigned-byte 32))))
    (call-with-backend-drawing-medium
     (lambda (medium)
       (let ((picture (backend-picture-after-drawing
                       medium (lambda (medium)
                                (backend-draw-rectangles medium '())
                                (funcall draw medium)))))
         (dotimes (index (array-total-size picture))
           (setf (row-major-aref pixels index)
                 (logior #xff000000 (row-major-aref picture index)))))))
    (make-instance 'clime:image-pattern :array pixels)))

(define-backend-property backend.scene.has-the-pixels-of-the-model
    ((scene (gen-drawing-portable-scene)) (dx (gen-drawing-offset)) (dy (gen-drawing-offset)))
    (:needs (:pixels :read-pixels :pixmaps) :cost :heavy)
  (destructuring-bind (operations transformation clip) (rest scene)
    (declare (ignore transformation))
    (drawing-check-operations
     (backend-scene-image (lambda (medium)
                            (draw-scene medium
                                        (list :scene operations (list :tr 1 0 0 1 dx dy) clip))))
     operations :band 2 :dx dx :dy dy :clip clip)))

(define-backend-property backend.pixmap.starts-transparent
    ((x (gen-integer-in 0 20)) (y (gen-integer-in 0 20)))
    (:needs (:pixels :read-pixels :pixmaps))
  (call-with-backend-drawing-medium
   (lambda (medium)
     (let ((pixmap (with-output-to-pixmap (pixmap-medium medium :width 30 :height 30)
                     (draw-rectangle* pixmap-medium x y (+ x 5) (+ y 5) :ink +red+))))
       (unwind-protect
            ;; A pixmap of the X server has no opacity.
            (when (typep pixmap 'mcclim-render::image-mirror-mixin)
              (let ((pixels (clime:pattern-array (mcclim-render:image-mirror-image pixmap))))
                (dotimes (row 30)
                  (dotimes (column 30)
                    (let ((opacity (ldb (byte 8 24) (aref pixels row column))))
                      (holds (= opacity (if (and (< -1 (- column x) 5) (< -1 (- row y) 5))
                                            255
                                            0))
                             "at ~D ~D" column row))))))
         (deallocate-pixmap pixmap))))))

;;; Files

(defun backend-document (draw)
  "The text of the file that DRAW makes when it draws on a stream of the subject."
  (let ((type (first (backend-subject-server-path *backend-subject*))))
    (uiop:with-temporary-file (:pathname file :type (string-downcase type))
      (climi::invoke-with-output-to-drawing-stream draw type file)
      (uiop:read-file-string file :external-format :latin-1))))

(defun backend-document-parts ()
  "How a file of the subject begins and ends."
  (ecase (first (backend-subject-server-path *backend-subject*))
    (:ps '("%!PS" "%%EOF"))
    (:pdf '("%PDF" "%%EOF"))
    (:svg '("<svg" "</svg>"))))

(defun backend-scene-visible-p (scene)
  "Whether SCENE leaves something on a white canvas. All of it can lie outside of its clip."
  (let ((image (render-scene scene)))
    (dotimes (y (image-height image) nil)
      (dotimes (x (image-width image))
        (unless (= #xffffffff (pixel image x y))
          (return-from backend-scene-visible-p t))))))

(define-backend-property backend.files.every-scene-is-written
    ((scene (gen-scene)))
    (:needs (:files) :cost :heavy)
  (let ((text (string-trim '(#\Space #\Newline #\Return)
                           (backend-document (lambda (stream) (draw-scene stream scene)))))
        (parts (backend-document-parts)))
    (holds (alexandria:starts-with-subseq (first parts) text))
    (holds (alexandria:ends-with-subseq (second parts) text))
    (when (backend-scene-visible-p scene)
      (classify :visible)
      (holds (> (length text)
                (length (string-trim '(#\Space #\Newline #\Return)
                                     (backend-document (constantly nil)))))))))

(defun backend-count-pages (text)
  "The number of pages that the PostScript or PDF file TEXT has."
  (loop with marker = (ecase (first (backend-subject-server-path *backend-subject*))
                        (:ps "%%Page: ")
                        (:pdf "/Type /Page"))
        for start = (search marker text) then (search marker text :start2 end)
        while start
        for end = (+ start (length marker))
        count (not (and (< end (length text)) (alpha-char-p (char text end))))))

(define-backend-property backend.files.new-page-begins-a-page
    ((scenes (list (gen-scene :max-operations 3) :min-length 1 :max-length 5)))
    (:needs (:files :pages) :cost :heavy)
  (let ((text (backend-document
               (lambda (stream)
                 (loop for (scene . others) on scenes
                       do (draw-scene stream scene)
                          (when others (new-page stream)))))))
    (holds (= (length scenes) (backend-count-pages text)))))
