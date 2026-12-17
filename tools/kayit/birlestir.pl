# Kayıt karelerini (ekran_turu/440x957) videoya dönüştürür: perl tools/kayit/birlestir.pl <geçici klasör> <çıktı.mp4>
use strict; my($T,$out)=@ARGV; my $D='ekran_turu/440x957';
open my $h,'<',"$D/log.png"; local $/; my $l=<$h>; my @e; push @e,[$1,$2,$3] while $l=~/\[(\d+),"(\w+)","([^"]*)"\]/g;
my %skip; my $net;
for(@e){ $net=$_->[0] if $_->[2] eq 'net'; if($_->[1] eq 'c' && $_->[2]=~/^Level (\d+)/ && $1>=5){ $skip{$_}=1 for $net+62..$_->[0]-1 } }
my $end=$e[-1][0]; my %map; my $n=0;
for my $f(0..$end-1){ $map{$f}=$n; next if $skip{$f}; link(sprintf("$D/v%05d.png",$f),sprintf("$T/seq/%05d.png",$n)) or die $!; $n++ }
$map{$end}=$n; my $fps=30; my $card=4; my $dur=$n/$fps;
my $B="fontfile='assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf'"; my $M="fontfile='assets/fonts/BarlowCondensed-SemiBold.ttf'";
my @c=grep{$_->[1] eq 'c'}@e; my $vf="pad=880:2052:0:140:color=0x0B1330";
for my $i(0..$#c){ my $a=$map{$c[$i][0]}/$fps; my $z=($i<$#c?$map{$c[$i+1][0]}:$n)/$fps; $vf.=sprintf(",drawtext=$M:text='%s':fontsize=40:fontcolor=white:x=(w-text_w)/2:y=50:enable='between(t,%.3f,%.3f)'",$c[$i][2],$a,$z-0.001) }
my $cf="color=c=0x0B1330:s=880x2052:r=$fps:d=$card,drawtext=$B:text='GOAL CHAOS':fontsize=150:fontcolor=0xFFD23F:x=(w-text_w)/2:y=700,drawtext=$M:text='Gameplay overview, version 1.0.0':fontsize=46:fontcolor=white:x=(w-text_w)/2:y=900,drawtext=$M:text='Rendered by the game at iPhone proportions.':fontsize=36:fontcolor=0xB9C2D8:x=(w-text_w)/2:y=1010,drawtext=$M:text='Levels are skipped between clips.':fontsize=36:fontcolor=0xB9C2D8:x=(w-text_w)/2:y=1064,fade=t=in:d=0.4,fade=t=out:st=".($card-0.4).":d=0.4";
my @in=('-framerate',$fps,'-i',"$T/seq/%05d.png"); my @mix; my $k=1; my $fc="[0:v]$vf,fade=t=in:d=0.3,fade=t=out:st=".($dur-0.6).":d=0.6,format=yuv420p[g];${cf},format=yuv420p[k];[k][g]concat=n=2:v=1[v];";
my($p)=grep{$_->[2]=~/^Level 1\./}@e; my($q)=grep{$_->[2]=~/^The pause/}@e; my $tp=$card+$map{$p->[0]}/$fps; my $tq=$card+$map{$q->[0]}/$fps; my $all=$card+$dur;
my $ad=sub{my($f,$st,$len,$vol,$loop)=@_; push @in,($loop?('-stream_loop','-1'):()),'-i',"assets/audio/$f.wav"; $fc.="[$k:a]aresample=44100,".($len?"atrim=0:$len,afade=t=in:d=0.5,afade=t=out:st=".($len-0.5).":d=0.5,":'')."volume=$vol,adelay=".int($st*1000).":all=1[a$k];"; push @mix,"[a$k]"; $k++};
$ad->('muzik_menu',0,$tp,0.38,1); $ad->('muzik_oyun',$tp,$tq-$tp,0.16,1); $ad->('muzik_menu',$tq,$all-$tq,0.38,1); $ad->('crowd',$tp,$tq-$tp,0.3,1);
my %v=(kick=>.85,net=>1,cheer=>.75); for(grep{$_->[1] eq 's'}@e){$ad->($_->[2],$card+$map{$_->[0]}/$fps,0,$v{$_->[2]}//.7,0)}
$fc.=join('',@mix)."amix=inputs=".@mix.":normalize=0:duration=longest,alimiter=limit=0.9[a]";
open my $o,'>',"$T/fc.txt"; print $o $fc; close $o;
system('ffmpeg','-y','-v','error',@in,'-filter_complex_script',"$T/fc.txt",'-map','[v]','-map','[a]','-t',$all,'-c:v','libx264','-preset','slow','-crf','25','-maxrate','780k','-bufsize','3000k','-pix_fmt','yuv420p','-c:a','aac','-b:a','96k','-movflags','+faststart',$out)==0 or die;
