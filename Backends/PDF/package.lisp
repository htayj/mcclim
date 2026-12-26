;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2017 by Cyrus Harmon <cyrus@bobobeach.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(defpackage #:clim-pdf
  (:use #:clim #:clim-extensions #:clim-lisp #:clim-backend)
  (:export #:with-output-to-pdf-stream)
  (:import-from #:clim-postscript
                #:*drawing-extent*
                #:argb-components
                #:ink-picture
                #:picture-transformation
                #:resolve-ink
                #:uniform-ink-p
                #:uniform-ink-values
                #:*page-outline*
                #:ellipse-outline
                #:make-outline
                #:outline-coordinates
                #:points-extent
                #:stroke-distance
                #:text-extent
                #:medium-clipping-cells
                #:line-style-scale
                #:miter-limit
                #:trace-outline
                #:transform-outline
                #:union-outlines)
  (:import-from #:clim-internals
                #:map-repeated-sequence
                #:with-transformed-position
                #:get-environment-variable
                #:port-text-style-mappings
                #:port-grafts))
