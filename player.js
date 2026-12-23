// 画面写真を、同じ場面を録った映像に置き換える。見えている間だけ動かし、押したキーを添える
{
  const [stop, play] = { ja: ["止める", "再生"], en: ["Pause", "Play"] }[document.documentElement.lang]
  const speed = 1.8
  const narrow = matchMedia("(max-width: 46rem)")
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches

  for (const shot of document.querySelectorAll(".shot[data-clip]")) {
    const clips = JSON.parse(shot.dataset.clip)
    const video = document.createElement("video")
    const keys = document.createElement("kbd")
    const button = document.createElement("button")
    let wanted = !still, visible = false, clip, frame = 0

    video.muted = video.loop = video.playsInline = true
    video.preload = "none"
    // src を変えても速さが戻らないように、既定値のほうを変える
    video.defaultPlaybackRate = video.playbackRate = speed
    video.setAttribute("aria-hidden", "true")
    keys.setAttribute("aria-hidden", "true")
    keys.className = "press"
    button.type = "button"
    shot.append(video, keys, button)

    function load() {
      clip = clips.find(c => c.small === narrow.matches) || clips[0]
      video.classList.remove("ready")
      video.src = clip.src
      // 画面写真と同じ場面から始めて、切り替わりを目立たせない
      video.addEventListener("loadedmetadata", () => { video.currentTime = clip.start }, { once: true })
    }
    function update() {
      button.textContent = wanted ? stop : play
      if (wanted && visible) {
        if (!clip) load()
        video.play().catch(() => {})
      } else video.pause()
    }
    function tick() {
      if (video.paused) return
      const now = video.currentTime
      const cue = clip.cues.findLast(([at]) => at <= now)
      const label = cue && now - cue[0] < .8 * speed ? cue[1] : ""
      if (label) keys.textContent = label
      keys.classList.toggle("on", !!label)
      cancelAnimationFrame(frame)
      frame = requestAnimationFrame(tick)
    }
    video.addEventListener("playing", () => { video.classList.add("ready"); tick() })
    button.onclick = () => { wanted = !wanted; update() }
    narrow.addEventListener("change", () => { if (clip) { load(); update() } })
    new IntersectionObserver(entries => { visible = entries.at(-1).isIntersecting; update() }, { threshold: .35 }).observe(shot)
    update()
  }
}
