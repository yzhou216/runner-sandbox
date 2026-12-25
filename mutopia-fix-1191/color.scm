;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;
;; SPDX-License-Identifier: 0BSD OR CC0-1.0
;;
;; Code for lilypond --evaluate that gives every grob a color of its own,
;; which encodes a serial number in 24 bits, and writes a line per grob to
;; the file that COLLIDE_TABLE names: the serial, the grob name, the input
;; location of its event, and the serials of related grobs (the vertical
;; axis group above it, its X and Y parents, and two grobs that it is
;; attached to, by its class).  Colors only change the color of the ink, so
;; the layout is that of a plain run.  Serials whose channels are all 0,
;; 127, 128, or 255 are skipped, so that the named colors of a piece and of
;; its titles do not read as grobs.

(define collide:port
  (let ((port (open-output-file (getenv "COLLIDE_TABLE") #:encoding "UTF-8")))
    (setvbuf port 'line)
    port))
(define collide:serial 0)
(define collide:ids (make-hash-table 65536))

(define (collide:reserved? s)
  (let ((named '(0 127 128 255)))
    (and (memv (quotient s 65536) named)
         (memv (remainder (quotient s 256) 256) named)
         (memv (remainder s 256) named))))

;; Serial of a grob, given on first use, or 0 for anything else
(define (collide:id g)
  (cond ((not (ly:grob? g)) 0)
        ((hashq-ref collide:ids g))
        (else
         (let loop ()
           (set! collide:serial (1+ collide:serial))
           (if (collide:reserved? collide:serial) (loop)))
         (hashq-set! collide:ids g collide:serial)
         collide:serial)))

(define (collide:location-of g)
  (let* ((ev (event-cause g))
         (o (and ev (ly:event-property ev 'origin #f))))
    (and (ly:input-location? o)
         (let ((l (ly:input-file-line-char-column o)))
           (format #f "~a:~a:~a" (car l) (cadr l) (caddr l))))))

(define (collide:grobs g key)
  (let ((a (ly:grob-object g key)))
    (if (ly:grob-array? a) (ly:grob-array->list a) '())))

(define (collide:origin g)
  (or (collide:location-of g)
      ;; Beams and other spanners without an event: their first stem or
      ;; their left bound
      (let ((stems (collide:grobs g 'stems)))
        (and (pair? stems) (collide:location-of (car stems))))
      (and (ly:spanner? g)
           (let ((b (ly:spanner-bound g LEFT)))
             (and (ly:grob? b)
                  (or (collide:location-of b)
                      (let ((heads (collide:grobs b 'note-heads)))
                        (and (pair? heads) (collide:location-of (car heads))))))))
      "-"))

(define (collide:axis-group g)
  (let loop ((p (ly:grob-parent g Y)))
    (cond ((not (ly:grob? p)) #f)
          ((grob::has-interface p 'vertical-axis-group-interface) p)
          (else (loop (ly:grob-parent p Y))))))

;; Stem of a bound of a slur: the stem of a note column, or the bound
(define (collide:bound-stem g dir)
  (let ((b (ly:spanner-bound g dir)))
    (if (ly:grob? b)
        (let ((stem (ly:grob-object b 'stem)))
          (if (ly:grob? stem) stem b))
        #f)))

(define (collide:relations g name)
  (case name
    ((NoteHead) (list (ly:grob-object g 'stem) #f))
    ((Stem) (list (ly:grob-object g 'beam) #f))
    ((Slur PhrasingSlur) (list (collide:bound-stem g LEFT) (collide:bound-stem g RIGHT)))
    ((Tie) (list (ly:spanner-bound g LEFT) (ly:spanner-bound g RIGHT)))
    (else (list #f #f))))

(define (collide:color g)
  (let ((s (collide:id g)))
    (catch #t
      (lambda ()
        (let* ((name (grob::name g))
               (rel (collide:relations g name)))
          (format collide:port "~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n"
                  s name (collide:origin g)
                  (collide:id (collide:axis-group g))
                  (collide:id (ly:grob-parent g X))
                  (collide:id (ly:grob-parent g Y))
                  (collide:id (car rel)) (collide:id (cadr rel)))))
      (lambda (key . args)
        (format collide:port "~a\t~a\t-\t0\t0\t0\t0\t0\n"
                s (catch #t (lambda () (grob::name g)) (lambda _ 'Unnamed)))
        (format (current-error-port) "collide: error ~s ~s\n" key args)))
    (list (/ (quotient s 65536) 255.0)
          (/ (remainder (quotient s 256) 256) 255.0)
          (/ (remainder s 256) 255.0))))

(let ((lily (resolve-module '(lily))))
  (module-set! lily 'all-grob-descriptions
               (map (lambda (entry)
                      (cons (car entry) (acons 'color collide:color (cdr entry))))
                    (module-ref lily 'all-grob-descriptions))))

;; \whiteout takes the color of its background from the property chain,
;; which a grob's markup fills with the grob's own properties, so it gets
;; the raw callback above.  Paint the background white, as a plain run
;; does when the piece sets no color.
(eval '(define-markup-command (whiteout layout props arg)
         (markup?)
         #:category other
         #:properties ((style 'box)
                       (thickness '()))
         (stencil-whiteout (interpret-markup layout props arg)
                           style
                           thickness
                           (ly:output-def-lookup layout 'line-thickness)
                           "white"))
      (resolve-module '(lily)))

;; Staves of each page, once the pages are laid out: for each page (counted
;; from 1 over the books of the run), the offset of each line on the page,
;; and for each system and each staff in it, the offset of the staff in the
;; system, its staff space, and the basic and minimum distance of its
;; spacing to the next staff, to COLLIDE_TABLE.sys.
;; Nothing in Scheme calls ly:paper-book-pages during output, so the dump
;; runs as the page-post-process of the default paper, which LilyPond calls
;; after page breaking; ly:book-process sets it on the paper it gets.
;; Pages that a book part already gave are not written again.
(define collide:sys-port
  (let ((port (open-output-file (string-append (getenv "COLLIDE_TABLE") ".sys") #:encoding "UTF-8")))
    (setvbuf port 'line)
    port))
(define collide:pages (make-hash-table 1024))
(define collide:page-count 0)
(define (collide:dump-page page pno)
  ;; Offset of each line on the page, downward from the top of the
  ;; printable area, as the page breaker placed it
  (let config-loop ((cs (ly:prob-property page 'configuration '())) (lno 1))
    (if (pair? cs)
        (begin
          (if (number? (car cs))
              (format collide:sys-port "config\t~a\t~a\t~a\n" pno lno (car cs)))
          (config-loop (cdr cs) (1+ lno)))))
  (let line-loop ((ls (ly:prob-property page 'lines '())) (lno 1))
    (if (pair? ls)
        (let ((sys (ly:prob-property (car ls) 'system-grob #f)))
          (if (ly:grob? sys)
              (for-each
               (lambda (g)
                 (catch #t
                   (lambda ()
                     (if (eq? (grob::name g) 'StaffSymbol)
                         (let* ((vag (collide:axis-group g))
                                (sp (and vag (ly:grob-property vag 'staff-staff-spacing #f)))
                                (get (lambda (k) (if (pair? sp) (or (assoc-get k sp) "-") "-"))))
                           (format collide:sys-port "~a\t~a\t~a\t~a\t~a\t~a\n"
                                   pno lno
                                   (ly:grob-relative-coordinate g sys Y)
                                   (ly:staff-symbol-staff-space g)
                                   (get 'basic-distance) (get 'minimum-distance)))))
                   (lambda (key . args)
                     (format collide:sys-port "error\t~a\t~a\t~s\n" pno lno key))))
               (ly:grob-array->list (ly:grob-object sys 'all-elements)))
              (format collide:sys-port "nosystem\t~a\t~a\n" pno lno))
          (line-loop (cdr ls) (1+ lno))))))
(define (collide:post-process layout pages)
  (catch #t
    (lambda ()
      (for-each
       (lambda (page)
         (if (not (hashq-ref collide:pages page))
             (begin
               (hashq-set! collide:pages page #t)
               (set! collide:page-count (1+ collide:page-count))
               (collide:dump-page page collide:page-count))))
       pages))
    (lambda (key . args)
      (format collide:sys-port "error\t-\t-\t~s\n" key))))
(let* ((var (module-variable (resolve-module '(lily)) 'ly:book-process))
       (orig (variable-ref var)))
  (variable-set! var
                 (lambda (book paper layout . rest)
                   (catch #t
                     (lambda ()
                       (ly:output-def-set-variable! paper 'page-post-process collide:post-process))
                     (lambda (key . args)
                       (format collide:sys-port "error\t-\t-\t~s\n" key)))
                   (apply orig book paper layout rest))))
