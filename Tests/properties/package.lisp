(cl:defpackage #:clim-properties
  (:use #:clim-lisp #:clim #:clime)
  (:shadow #:replay)
  (:import-from #:clim-test-util
                #:start-own-process #:join-own-process #:call-in-own-process)
  (:import-from #:check-it
                #:generator #:generate #:shrink #:def-generator #:def-genex-macro
                #:tuple #:guard #:chain #:*size* #:*list-size*)
  (:export #:generator #:generate #:shrink #:def-generator #:def-genex-macro
           #:tuple #:guard #:chain #:*size* #:*list-size*)
  ;; Driver
  (:export #:defproperty #:holds #:discard #:classify #:define-regression
           #:replay #:run-properties #:main #:property-violation
           #:check-property #:deep-budget-p
           #:outcome-status #:outcome-trials #:outcome-discards
           #:outcome-classes #:outcome-failure
           #:failure-seed #:failure-trial #:failure-size #:failure-kind
           #:failure-descriptors #:failure-shrunk #:failure-condition)
  ;; Planted defects
  (:export #:define-planted-defect #:call-original #:with-planted-defect
           #:check-planted-defects)
  ;; Descriptors and general generators
  (:export #:define-generator #:define-descriptor #:realize #:valid-descriptor-p
           #:frequency #:gen-integer-in #:gen-member #:gen-natural #:gen-boolean
           #:gen-rational #:gen-nonzero-rational #:gen-float
           #:gen-string-of #:gen-ascii-string #:gen-unicode-string
           #:gen-bidi-string)
  ;; Geometry generators
  (:export #:gen-coordinate #:gen-rational-coordinate #:gen-float-coordinate
           #:gen-point #:gen-rectangle #:gen-degenerate-rectangle
           #:gen-line #:gen-polygon #:gen-convex-polygon #:gen-simple-polygon
           #:gen-polyline #:gen-ellipse #:gen-rectangle-set
           #:gen-region-expr #:gen-area-expr #:gen-path-expr
           #:gen-transformation #:gen-translation #:gen-scaling
           #:gen-rectilinear-transformation #:gen-invertible-transformation
           #:gen-singular-transformation #:gen-reflection #:gen-rotation)
  ;; Scenes and raster images
  (:export #:+canvas-size+ #:gen-ink #:gen-translucent-ink #:gen-line-style
           #:gen-text-style #:gen-draw-op #:gen-scene #:draw-op #:draw-scene
           #:with-raster-image #:render-scene #:pixel #:ink-pixel
           #:image-width #:image-height #:images-equal #:image-diff-count))


(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties)

(macrolet ((define-module-suites (&rest modules)
             `(progn
                ,@(loop for module in modules
                        collect `(5am:def-suite
                                     ,(alexandria:make-keyword
                                      (format nil "MCCLIM.PROPERTIES.~A" module))
                                   :in :mcclim.properties)))))
  (define-module-suites self-test geometry drawing records redisplay formatting
    presentations input commands sheets layout))
