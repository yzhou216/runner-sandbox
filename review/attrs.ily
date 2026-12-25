% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Settings for the SVG backend that wrap the stencil of every grob in a
% group naming its class, its source location, its system, and details
% such as the glyph of an accidental, so that a script can measure ink
% contacts between grobs

#(define (review-clean text)
   (list->string
    (map (lambda (c)
           (if (or (char-alphabetic? c) (char-numeric? c)
                   (memv c '(#\space #\. #\, #\: #\/ #\_ #\- #\+ #\( #\))))
               c
               #\_))
         (string->list text))))

#(define (review-loc grob)
   (let* ((ev (event-cause grob))
          (loc (and ev (ly:event-property ev 'origin #f))))
     (if (ly:input-location? loc)
         (let ((l (ly:input-file-line-char-column loc)))
           (review-clean (format #f "~a:~a:~a" (car l) (cadr l) (caddr l))))
         "")))

#(define (review-detail grob)
   (let ((name (grob::name grob)))
     (review-clean
      (cond
       ((memq name '(Accidental AccidentalCautionary AccidentalSuggestion
                     TrillPitchAccidental))
        (let ((g (ly:grob-property grob 'glyph-name #f)))
          (if (string? g) g "")))
       ((eq? name 'Script)
        (let ((s (ly:grob-property grob 'script-stencil #f)))
          (if (pair? s) (format #f "~a" (cdr s)) "")))
       ((memq name '(DynamicText TextScript InstrumentName
                     ShortInstrumentName TextMark RehearsalMark
                     MetronomeMark BarNumber LyricText
                     MultiMeasureRestText MultiMeasureRestNumber
                     TupletNumber Fingering StringNumber BassFigure))
        (let ((t (ly:grob-property grob 'text #f)))
          (if (markup? t)
              (catch #t (lambda () (markup->string t)) (lambda args "?"))
              "")))
       ((eq? name 'Stem)
        (format #f "~a" (ly:grob-property grob 'direction 0)))
       ((memq name '(Slur Tie PhrasingSlur))
        (format #f "~a" (ly:grob-property grob 'direction 0)))
       (else "")))))

#(define (review-system grob)
   (let ((sys (ly:grob-system grob)))
     (if (ly:grob? sys) (number->string (object-address sys) 16) "")))

#(define (review-staff grob)
   (let ((ss (ly:grob-object grob 'staff-symbol #f)))
     (if (ly:grob? ss) (number->string (object-address ss) 16) "")))

#(define (review-attributes grob)
   `((class . ,(symbol->string (grob::name grob)))
     (data-id . ,(number->string (object-address grob) 16))
     (data-loc . ,(review-loc grob))
     (data-sys . ,(review-system grob))
     (data-staff . ,(review-staff grob))
     (data-detail . ,(review-detail grob))))

#(define review-grob-descriptions
   (map (lambda (entry)
          (cons (car entry)
                (acons 'output-attributes review-attributes
                       (alist-delete 'output-attributes (cdr entry)))))
        all-grob-descriptions))

\layout {
  \context {
    \Global
    \grobdescriptions #review-grob-descriptions
  }
}

% Text that Pango sets comes out of the SVG backend as <text>, whose glyph
% positions a renderer chooses.  After it, write each glyph of the
% glyph-string that Pango gave, with its font file, glyph index, and
% origin, so that the script can draw its outline with fontTools.
#(define (review-glyphs args dx dy)
   (let* ((size (list-ref args 2))
          (glyphs (list-ref args 4))
          (file (list-ref args 5))
          (face (list-ref args 6)))
     (let loop ((gs glyphs) (cur 0.0) (acc '()))
       (if (null? gs)
           (string-concatenate (reverse acc))
           (let* ((g (car gs))
                  (w (list-ref g 0))
                  (x (list-ref g 2))
                  (y (list-ref g 3))
                  (gi (list-ref g 4))
                  (gn (list-ref g 5))
                  (s (ly:format "<reviewglyph x=\"~4f\" y=\"~4f\" w=\"~4f\" gi=\"~a\" gn=\"~a\" size=\"~4f\" face=\"~a\" file=\"~a\"/>\n"
                                (+ dx cur x) (- (+ dy y)) w gi
                                (if (string? gn) (review-clean gn) "")
                                size face file)))
             (loop (cdr gs) (+ cur w) (cons s acc)))))))

#(define (review-glyph-elements expr dx dy)
   (cond
    ((not (pair? expr)) "")
    ((and (eq? (car expr) 'glyph-string) (>= (length expr) 8))
     (review-glyphs (cdr expr) dx dy))
    ((and (eq? (car expr) 'translate-stencil) (pair? (cadr expr)))
     (review-glyph-elements (caddr expr)
                            (+ dx (car (cadr expr)))
                            (+ dy (cdr (cadr expr)))))
    ((eq? (car expr) 'combine-stencil)
     (string-concatenate
      (map (lambda (e) (review-glyph-elements e dx dy)) (cdr expr))))
    (else
     (ly:format "<reviewglyphunknown head=\"~a\"/>\n"
                (review-clean (format #f "~a" (car expr)))))))

#(let* ((mod (resolve-module '(lily output-svg)))
        (alist (module-ref mod 'stencil-dispatch-alist))
        (entry (assq 'utf-8-string alist))
        (old (cdr entry)))
   (set-cdr! entry
             (lambda (desc string orig)
               (string-append (old desc string orig)
                              (review-glyph-elements orig 0 0)))))
