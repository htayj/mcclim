(cl:in-package #:clim-properties)

(define-regression redisplay.fixed.records-match-full-display.pin-1
    redisplay.fixed.records-match-full-display
  (:document (:row 0 :rectangle 0) (:row 1 :fixed 0))
  (:script ((:insert 0 (:row 0 :fixed 0)) (:swap 0 2))))

(define-regression redisplay.text.replaced-text-is-erased.pin-1
    redisplay.text.replaced-text-is-erased
  "W")

(define-regression redisplay.text.unchanged-text-looks-the-same.pin-1
    redisplay.text.unchanged-text-looks-the-same
  "W")

(define-regression redisplay.unnamed-bodies-are-cached.pin-1
    redisplay.unnamed-bodies-are-cached
  (0))
