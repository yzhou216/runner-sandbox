% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Emulation of #(ly:set-option 'old-relative) of LilyPond 2.4 to 2.16 in
% LilyPond 2.26, for lilypond -dinclude-settings=old-relative.ly.  With the
% option, Music_sequence::simultaneous_relative_callback (2.6 to 2.16) and
% Simultaneous_music::to_relative_octave (2.4) made the elements of
% << A B ... >> relative to each other in turn, as without it, and returned
% the pitch at the end of A, rather than of the last element, as the
% reference for the music that follows.  The rest of what the option
% touched had no effect: make_music_relative stored last-pitch on the music
% inside \relative, and Relative_octave_music read it from the
% RelativeOctaveMusic around it, so it never found it.  Chords <c e g> are
% EventChord music, whose reference is their first note in every version.
%
% Each << >> whose two references differ gets a warning at its location,
% with the reference that old-relative gave and the one that LilyPond 2.26
% gives.

#(define (old-relative-simultaneous music pitch)
   (let loop ((elements (ly:music-property music 'elements))
              (last pitch)
              (first #f))
     (if (null? elements)
         (let ((old (or first pitch)))
           (if (not (and (= (ly:pitch-octave old) (ly:pitch-octave last))
                         (= (ly:pitch-notename old) (ly:pitch-notename last))))
               (ly:input-warning (ly:music-property music 'origin)
                                 "old-relative: reference ~a, not ~a"
                                 old last))
           old)
         (let ((end (ly:make-music-relative! (car elements) last)))
           (loop (cdr elements) end (or first end))))))

relative =
#(define-music-function (pitch music) ((ly:pitch?) ly:music?)
   (music-map
    (lambda (m)
      (if (eq? (ly:music-property m 'name) 'SimultaneousMusic)
          (ly:music-set-property! m 'to-relative-callback
                                  old-relative-simultaneous))
      m)
    music)
   (ly:make-music-relative! music
                            (or pitch
                                (ly:make-pitch
                                 -1
                                 (quotient
                                  (ly:pitch-steps (ly:make-pitch 1 0))
                                  2))))
   (make-music 'RelativeOctaveMusic 'element music))
