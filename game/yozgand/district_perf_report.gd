extends RefCounted
## Local diagnostic, no collection, network, device ID or location. The copy
## text describes measured whole-frame rhythm and last-frame engine counters.
# A gap longer than the measurement window cannot form a fresh 3 s sample.
# Keep it visible as an interruption; shorter hitches remain in frame stats.
static func is_long_interruption(gap_usec:int)->bool:
 return gap_usec>3_000_000
static func ms(v:float,measured:=true)->String:
 return "%.2f мс"%v if measured and is_finite(v) and v>0. else "дастрас нест"
static func mib(v:float)->String:
 return "%.1f MiB"%(v/1048576.) if is_finite(v) and v>0. else "дастрас нест"
static func reason(fps:float,gpu:float,cpu_render:float,process:float,physics:float)->String:
 if fps<=0.:return "Намунаи бозӣ ҳанӯз нест."
 if fps>=30.:return "Дар ин намуна ҳадди миёнаи 30 FPS иҷро шуд; таваққуфҳои кӯтоҳ алоҳида нишон дода шудаанд."
 if gpu>33.33 and gpu>maxf(cpu_render,maxf(process,physics)):return "Маҳдудияти эҳтимолӣ GPU/тасвир аст: вақти ченшудаи GPU аз 33,3 мс зиёд аст."
 if maxf(cpu_render,maxf(process,physics))>33.33:return "Маҳдудияти эҳтимолӣ кори CPU, скриптҳо ё физика аст; ҳисобкунакҳои зерро муқоиса кунед."
 return "FPS аз 30 паст аст, аммо ин ҳисобкунакҳо сабаби ягонаи исботшуда нишон намедиҳанд. Навбати драйвер, боркунии ассет ё гармӣ метавонад таъсир расонад; аз ин намуна муайян нашудааст."
static func format_report(s:Dictionary)->String:
 var fps:=float(s.get("fps",0.))
 var gpu:=float(s.get("gpu_ms",0.))
 var cpu_render:=float(s.get("render_cpu_ms",0.))
 var process:=float(s.get("process_ms",0.))
 var physics:=float(s.get("physics_ms",0.))
 var size_px:Vector2i=s.get("resolution",Vector2i.ZERO)
 var labels:=["Паст","Миёна","Баланд","Ultra"]
 var lines:PackedStringArray=[
  "ТАШХИСИ МАҲАЛЛИИ VEYLROAD / OROM",
  "Дастгоҳ: "+str(s.get("model","номаълум"))+" | "+str(s.get("platform",""))+" "+str(s.get("os","")),
  "CPU: "+str(s.get("cpu","номаълум"))+" | ядроҳои мантиқӣ: "+str(s.get("cores","номаълум")),
  "GPU: "+str(s.get("adapter","номаълум"))+" | драйвер: "+str(s.get("driver","номаълум")),
  "Муҳаррик: "+str(s.get("engine","номаълум"))+" | renderer: "+str(s.get("renderer","номаълум")),
  "Сохт: "+str(s.get("build","номаълум"))+" | ҳолат: "+str(s.get("mode","номаълум")),
  "Сифат: "+labels[clampi(int(s.get("quality",0)),0,3)]+" | тасвир: %d × %d | масштаб: %.0f%%"%[size_px.x,size_px.y,float(s.get("scale",1.))*100.],
  "Суръати экран: %.1f Hz | ҳадди FPS: %s"%[float(s.get("refresh",0.)),str(s.get("cap","номаълум"))],
  "MSAA: "+str(s.get("msaa","номаълум"))+(" | SMAA: фаъол" if s.get("smaa",false) else "")+" | соя: "+str(s.get("shadow_atlas","номаълум")),
  "Намунаи бозии фаъол: %.2f сония, %d кадр"%[float(s.get("seconds",0.)),int(s.get("frames",0))],
  "FPS-и миёна: %.1f | миёнаи кадр: %s | P95: %s | дарозтарин кадр: %s"%[fps,ms(float(s.get("mean_ms",0.))),ms(float(s.get("p95_ms",0.))),ms(float(s.get("max_ms",0.)))],
  "Қатъшавии дарози ченкунӣ аз оғози саҳна (>3 с): %d | дарозтарин: %s. Сабаб (таваққуф ё яхбандӣ) тасдиқ нашудааст; аз FPS-и фаъол ҷудо аст."%[int(s.get("interruption_count",0)),ms(float(s.get("interruption_max_ms",0.)))],
  "CPU: process (скрипт/муҳаррик): "+ms(process)+" | physics: "+ms(physics),
  "Вақти тасвири кадри охир (танҳо viewport-и бозӣ): CPU "+ms(cpu_render)+" | GPU "+ms(gpu),
  "Фармонҳои тасвир: %d | секунҷаҳо: %d | фармонҳои соя: %d"%[int(s.get("draws",0)),int(s.get("triangles",0)),int(s.get("shadow_draws",0))],
  "Хотираи муҳаррик: "+mib(float(s.get("engine_bytes",0.)))+" | хотираи видеоии гузоришшуда: "+mib(float(s.get("video_bytes",0.))),
  "RAM-и умумии дастгоҳ: "+mib(float(s.get("ram_total",0.)))+" | RAM-и дастрас: "+mib(float(s.get("ram_available",0.))),
  "Арзёбӣ: "+reason(fps,gpu,cpu_render,process,physics),
  "Маҳдудият: вақтҳои process/physics ва CPU/GPU ченакҳои гуногунанд, якдигарро ҷамъ накунед. FPS аз фосилаи кадрҳои муҳаррик аст, на ченаки мустақили экрани Android. Ҳарорат ва фоизи пурбории кулли дастгоҳ чен нашудаанд. Маълумоти набударо ҳамчун сифр ё сабаби қатъӣ ҳисоб накунед."
 ]
 return "\n".join(lines)
