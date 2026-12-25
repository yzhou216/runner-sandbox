% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Gives every grob with a stencil a color of its own, a 24-bit identifier,
% and writes a table of the identifiers to the file that RV_TABLE names:
%   G id name instance staff origin       a grob
%   S id staff instance system rel-y rel-staff-space lines   a staff piece
%   I instance line-width                 a Score context
%   R kind id other-id                    a relation between two grobs
% Each broken piece of a StaffSymbol gets an identifier of its own, given
% when its stencil is made, after page layout.  Color changes no extent, so
% the layout is the same as without this file.

\version "2.26.0"

#(begin
  (define rv:port #f)
  (define rv:next 0)
  (define rv:ninst 0)
  (define rv:systems (make-hash-table 64))
  (define rv:staves (make-hash-table 64))
  (define rv:ids (make-hash-table 100000))
  (define (rv:out)
    (if (not rv:port)
        (set! rv:port (open-output-file (or (getenv "RV_TABLE") "rv-table.tsv"))))
    rv:port)
  (define (rv:new-id!)
    (set! rv:next (1+ rv:next))
    ;; Skip identifiers whose color could be mistaken for black or white
    (if (>= rv:next 16777000) (ly:error "rv-color: too many grobs"))
    rv:next)
  (define (rv:rgb id)
    (list (/ (logand (ash id -16) 255) 255.0)
          (/ (logand (ash id -8) 255) 255.0)
          (/ (logand id 255) 255.0)))
  (define (rv:origin grob)
    (let loop ((c (ly:grob-property grob 'cause)) (n 0))
      (cond ((> n 6) "-")
            ((ly:stream-event? c)
             (let ((o (ly:event-property c 'origin)))
               (if (ly:input-location? o)
                   (let ((l (ly:input-file-line-char-column o)))
                     (format #f "~a:~a:~a" (car l) (cadr l) (cadddr l)))
                   "-")))
            ((ly:grob? c) (loop (ly:grob-property c 'cause) (1+ n)))
            (else "-"))))
  (define (rv:staff-number ctx)
    (if (not ctx)
        0
        (or (hashq-ref rv:staves ctx)
            (let ((n (1+ (hash-count (const #t) rv:staves))))
              (hashq-set! rv:staves ctx n)
              n))))
  (define (rv:system-number sys)
    (if (not (ly:grob? sys))
        0
        (or (hashq-ref rv:systems sys)
            (let ((n (1+ (hash-count (const #t) rv:systems))))
              (hashq-set! rv:systems sys n)
              n))))
  (define (rv:id grob) (and (ly:grob? grob) (hashq-ref rv:ids grob)))
  (define (rv:grob-list x)
    (cond ((ly:grob-array? x) (ly:grob-array->list x))
          ((ly:grob? x) (list x))
          (else '())))
  (define (rv:relate kind a bs)
    (let ((ia (rv:id a)))
      (if ia
          (for-each (lambda (b)
                      (let ((ib (rv:id b)))
                        (if ib (format (rv:out) "R\t~a\t~a\t~a\n" kind ia ib))))
                    bs))))
  (define (rv:column-parts col)
    (if (ly:grob? col)
        (append (rv:grob-list (ly:grob-object col 'stem))
                (rv:grob-list (ly:grob-object col 'note-heads)))
        '()))
  (define (rv:relations grob)
    (let ((name (grob::name grob)))
      (case name
        ((Stem)
         (rv:relate 'stem-head grob (rv:grob-list (ly:grob-object grob 'note-heads)))
         (rv:relate 'stem-flag grob (rv:grob-list (ly:grob-object grob 'flag))))
        ((Beam)
         (rv:relate 'beam-stem grob (rv:grob-list (ly:grob-object grob 'stems))))
        ((NoteHead Rest)
         (rv:relate 'head-dot grob (rv:grob-list (ly:grob-object grob 'dot)))
         (rv:relate 'head-acc grob (rv:grob-list (ly:grob-object grob 'accidental-grob))))
        ((ClefModifier)
         (rv:relate 'mod-clef grob (rv:grob-list (ly:grob-parent grob X))))
        ((Slur PhrasingSlur)
         (rv:relate 'slur-end grob
                    (append (rv:column-parts (ly:spanner-bound grob LEFT))
                            (rv:column-parts (ly:spanner-bound grob RIGHT)))))
        ((Tie)
         (rv:relate 'tie-end grob
                    (list (ly:spanner-bound grob LEFT) (ly:spanner-bound grob RIGHT))))
        (else #f))))
  (define (rv:wrap-staff-symbol! grob staff inst)
    (let ((orig (ly:grob-property-data grob 'stencil)))
      (ly:grob-set-property!
       grob 'stencil
       (lambda (g)
         (let ((st (if (procedure? orig) (orig g) orig)))
           (if (ly:stencil? st)
               (let* ((pid (rv:new-id!))
                      (sys (ly:grob-system g))
                      (rely (if (ly:grob? sys) (ly:grob-relative-coordinate g sys Y) 0))
                      (lines (ly:grob-property g 'line-count 5)))
                 (format (rv:out) "S\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n"
                         pid staff inst (rv:system-number sys) rely
                         (ly:staff-symbol-staff-space g) lines)
                 (stencil-with-color st (rv:rgb pid)))
               st))))))
  (define (rv:engraver context)
    (let ((inst #f) (grobs '()) (said #f))
      (make-engraver
       ((initialize engraver)
        (set! rv:ninst (1+ rv:ninst))
        (set! inst rv:ninst))
       (acknowledgers
        ((grob-interface engraver grob source)
         (let ((st (ly:grob-property-data grob 'stencil)))
           (if (and st (not (null? st)))
               (let* ((name (grob::name grob))
                      (sctx (ly:context-find (ly:translator-context source) 'Staff))
                      (staff (rv:staff-number sctx)))
                 (if (not said)
                     (begin
                       (set! said #t)
                       (format (rv:out) "I\t~a\t~a\n" inst
                               (ly:output-def-lookup (ly:grob-layout grob) 'line-width))))
                 (if (eq? name 'StaffSymbol)
                     (rv:wrap-staff-symbol! grob staff inst)
                     (let ((id (rv:new-id!)))
                       (hashq-set! rv:ids grob id)
                       (ly:grob-set-property! grob 'color (rv:rgb id))
                       (format (rv:out) "G\t~a\t~a\t~a\t~a\t~a\n"
                               id name inst staff (rv:origin grob))
                       (set! grobs (cons grob grobs)))))))))
       ((finalize engraver)
        (for-each rv:relations grobs)
        (set! grobs '())
        (force-output (rv:out)))))))

\layout {
  \context {
    \Score
    \consists #rv:engraver
  }
}
