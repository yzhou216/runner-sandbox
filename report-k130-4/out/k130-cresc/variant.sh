
sed --in-place 's/\\LowerText <>\\cresc a4:16 bes8:/\\LowerText a4:16 <>\\cresc bes8:/' ftp/MozartWA/KV130/k130/k130-lys/violin1-i.ly
sed --in-place 's/c8( b) <>\\cresc c( b) c( b)/c8( b) c( <>\\cresc b) c( b)/' ftp/MozartWA/KV130/k130/k130-lys/violin1-iii.ly
sed --in-place "s/<>\\\\cresc f'4: g8:/f'4: <>\\\\cresc g8:/" ftp/MozartWA/KV130/k130/k130-lys/violin2-i.ly
sed --in-place 's/es8( d) <>\\cresc es( d)/es8( d) es( <>\\cresc d)/' ftp/MozartWA/KV130/k130/k130-lys/violin2-iii.ly
