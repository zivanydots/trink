$ErrorActionPreference='Stop'
# Deterministic font rendering, not an image-generation model. No font file
# or Blizzard artwork is redistributed; the output is just the letters TR.
Add-Type -AssemblyName System.Drawing
$media=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../Trink/Media'))
$bitmap=[Drawing.Bitmap]::new(256,256,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics=[Drawing.Graphics]::FromImage($bitmap)
$format=[Drawing.StringFormat]::new()
$font=$null;$brush=$null
try {
 $graphics.Clear([Drawing.Color]::Black)
 $graphics.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
 $format.Alignment=[Drawing.StringAlignment]::Center
 $format.LineAlignment=[Drawing.StringAlignment]::Center
 $format.FormatFlags=[Drawing.StringFormatFlags]::NoWrap
 $font=[Drawing.Font]::new('Georgia',180,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
 $width=$graphics.MeasureString('TR',$font).Width
 if($width -gt 234){$font.Dispose();$font=[Drawing.Font]::new('Georgia',180*234/$width,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)}
 $brush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255,255,210,0))
 $graphics.DrawString('TR',$font,$brush,[Drawing.RectangleF]::new(0,-2,256,256),$format)
 $bitmap.Save((Join-Path $media 'Icon.png'),[Drawing.Imaging.ImageFormat]::Png)
 $bytes=[byte[]]::new(18+256*256*4)
 $bytes[2]=2;$bytes[13]=1;$bytes[15]=1;$bytes[16]=32;$bytes[17]=8
 $index=18
 for($y=255;$y -ge 0;$y--){for($x=0;$x -lt 256;$x++){
  $pixel=$bitmap.GetPixel($x,$y)
  $bytes[$index++]=$pixel.B;$bytes[$index++]=$pixel.G;$bytes[$index++]=$pixel.R;$bytes[$index++]=255
 }}
 [IO.File]::WriteAllBytes((Join-Path $media 'Icon.tga'),$bytes)
 Write-Output ('Rendered TR monogram using '+$font.FontFamily.Name+'; wrote PNG and uncompressed 32-bit TGA.')
}finally{
 if($font){$font.Dispose()};if($brush){$brush.Dispose()}
 $format.Dispose();$graphics.Dispose();$bitmap.Dispose()
}

# A separate, small bag badge keeps the same monogram without squeezing the
# letters or putting a solid black square over the item's artwork.
$badge=[Drawing.Bitmap]::new(128,128,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
$badgeGraphics=[Drawing.Graphics]::FromImage($badge)
$badgeFormat=[Drawing.StringFormat]::new()
$badgeFont=$null;$badgeBrush=$null
try {
 $badgeGraphics.Clear([Drawing.Color]::Transparent)
 for($y=0;$y -lt 128;$y++){for($x=0;$x -lt 128;$x++){
  $dx=($x-63.5)/62;$dy=($y-63.5)/62
  $radius=[Math]::Sqrt($dx*$dx+$dy*$dy)
  if($radius -lt 1){
   $t=[Math]::Min(1,[Math]::Max(0,($radius-.72)/.28))
   $smooth=$t*$t*(3-2*$t)
   $alpha=[int][Math]::Round(230*(1-$smooth))
   $badge.SetPixel($x,$y,[Drawing.Color]::FromArgb($alpha,0,0,0))
  }
 }}
 $badgeGraphics.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
 $badgeFormat.Alignment=[Drawing.StringAlignment]::Center
 $badgeFormat.LineAlignment=[Drawing.StringAlignment]::Center
 $badgeFormat.FormatFlags=[Drawing.StringFormatFlags]::NoWrap
 $badgeFont=[Drawing.Font]::new('Georgia',112,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
 $width=$badgeGraphics.MeasureString('TR',$badgeFont).Width
 if($width -gt 124){$badgeFont.Dispose();$badgeFont=[Drawing.Font]::new('Georgia',112*124/$width,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)}
 $badgeBrush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255,255,210,0))
 $badgeGraphics.DrawString('TR',$badgeFont,$badgeBrush,[Drawing.RectangleF]::new(0,-1,128,128),$badgeFormat)
 # Reinforce only the T's thin top bar before WoW scales it to 22px.
 $badgeGraphics.SetClip([Drawing.Rectangle]::new(0,0,63,128))
 foreach($offset in @(-4,2)){
  $badgeGraphics.DrawString('TR',$badgeFont,$badgeBrush,[Drawing.RectangleF]::new(0,$offset,128,128),$badgeFormat)
 }
 $badgeGraphics.ResetClip()
 # The R starts beyond the T's clip. Give its fine strokes the same coverage.
 $badgeGraphics.SetClip([Drawing.Rectangle]::new(64,0,64,128))
 foreach($offset in @(-4,2)){
  $badgeGraphics.DrawString('TR',$badgeFont,$badgeBrush,[Drawing.RectangleF]::new(0,$offset,128,128),$badgeFormat)
 }
 $badgeGraphics.ResetClip()
 $badge.Save((Join-Path $media 'BagBadge.png'),[Drawing.Imaging.ImageFormat]::Png)
 $badgeBytes=[byte[]]::new(18+128*128*4)
 $badgeBytes[2]=2;$badgeBytes[12]=128;$badgeBytes[14]=128;$badgeBytes[16]=32;$badgeBytes[17]=8
 $index=18
 for($y=127;$y -ge 0;$y--){for($x=0;$x -lt 128;$x++){
  $pixel=$badge.GetPixel($x,$y)
  $badgeBytes[$index++]=$pixel.B;$badgeBytes[$index++]=$pixel.G;$badgeBytes[$index++]=$pixel.R;$badgeBytes[$index++]=$pixel.A
 }}
 [IO.File]::WriteAllBytes((Join-Path $media 'BagBadge.tga'),$badgeBytes)
 Write-Output 'Rendered soft TR item badge; wrote PNG and alpha-preserving 32-bit TGA.'
}finally{
 if($badgeFont){$badgeFont.Dispose()};if($badgeBrush){$badgeBrush.Dispose()}
 $badgeFormat.Dispose();$badgeGraphics.Dispose();$badge.Dispose()
}
