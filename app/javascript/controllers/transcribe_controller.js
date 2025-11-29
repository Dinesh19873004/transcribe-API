import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["startBtn", "stopBtn", "live", "final", "summary", "copyTranscriptionBtn", "copySummaryBtn"]

  connect() {
    this.chunks = []
    this.mediaRecorder = null
    this.recognition = null
  }

  async start() {
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true })
      this.startMediaRecording(stream)
      this.startSpeechRecognition()
      this.startBtnTarget.disabled = true
      this.stopBtnTarget.disabled = false
    } catch (err) {
      alert('Microphone access denied: ' + err.message)
    }
  }

  startMediaRecording(stream) {
  this.chunks = []

  let options = {}

  if (MediaRecorder.isTypeSupported("audio/webm;codecs=opus")) {
    options.mimeType = "audio/webm;codecs=opus"
  } else if (MediaRecorder.isTypeSupported("audio/webm")) {
    options.mimeType = "audio/webm"
  } else if (MediaRecorder.isTypeSupported("audio/mp4")) {
    options.mimeType = "audio/mp4"
  } else if (MediaRecorder.isTypeSupported("audio/mpeg")) {
    options.mimeType = "audio/mpeg"
  } else {
    // Safari fallback – PCM WAV raw
    options.mimeType = ""
  }

  console.log("Using mimeType:", options.mimeType)

  this.mediaRecorder = new MediaRecorder(stream, options)

  this.mediaRecorder.ondataavailable = (e) => {
    if (e.data && e.data.size > 0) {
      this.chunks.push(e.data)
      console.log("Chunk received", e.data.size)
    } else {
      console.log("EMPTY chunk")
    }
  }

  this.mediaRecorder.start(200) // chunk every 200ms (important!)
}


  startSpeechRecognition() {
    const SpeechRecognition = window.SpeechRecognition || window.webkitSpeechRecognition
    if (!SpeechRecognition) {
      this.liveTarget.textContent = '(Live transcription not supported)'
      return
    }

    this.recognition = new SpeechRecognition()
    this.recognition.lang = 'en-US'
    this.recognition.interimResults = true
    this.recognition.continuous = true

    this.recognition.onresult = (event) => {
      let interim = ''
      let final = ''
      for (let i = event.resultIndex; i < event.results.length; i++) {
        const r = event.results[i]
        if (r.isFinal) final += r[0].transcript
        else interim += r[0].transcript
      }
      this.liveTarget.textContent = final + '\n' + interim
    }

    this.recognition.onerror = (e) => console.error('SpeechRecognition error', e)
    this.recognition.start()
  }

  async stop() {
    if (this.mediaRecorder && this.mediaRecorder.state !== 'inactive') {
      this.mediaRecorder.stop()
    }

    if (this.recognition) {
      try { this.recognition.stop() } catch(e) {}
    }

    this.startBtnTarget.disabled = false
    this.stopBtnTarget.disabled = true

    // ⭐ FIX: Prevent empty uploads
    if (this.chunks.length === 0) {
      this.finalTarget.textContent = "No audio captured"
      return
    }

    const blob = new Blob(this.chunks, { type: "audio/webm" })
    const fd = new FormData()
    fd.append('audio', blob, 'recording.webm')
    fd.append('client_transcript', this.liveTarget.textContent)

    this.finalTarget.textContent = 'Uploading & processing...'
    this.summaryTarget.textContent = ''

    const resp = await fetch('/transcriptions', { method: 'POST', body: fd })

    if (!resp.ok) {
      const err = await resp.text()
      this.finalTarget.textContent = 'Error: ' + err
      return
    }

    const data = await resp.json()
    this.finalTarget.textContent = data.final_text || '(No transcription)'
    this.summaryTarget.textContent = data.summary || '(No summary)'
    
    // Show copy buttons if we have content
    if (data.final_text) {
      this.copyTranscriptionBtnTarget.style.display = 'inline-block'
    }
    if (data.summary) {
      this.copySummaryBtnTarget.style.display = 'inline-block'
    }
    
    // Add link to view full summary page
    if (data.id) {
      const summaryLink = document.createElement('p')
      summaryLink.innerHTML = `<a href="/summary/${data.id}" style="color: #667eea; text-decoration: none; font-weight: 500;">→ View Full Summary Page</a>`
      this.summaryTarget.appendChild(summaryLink)
    }
  }

  async copyTranscription() {
    await this.copyToClipboard(this.finalTarget.textContent, this.copyTranscriptionBtnTarget)
  }

  async copySummary() {
    // Get text without the link
    const summaryText = this.summaryTarget.textContent.split('→')[0].trim()
    await this.copyToClipboard(summaryText, this.copySummaryBtnTarget)
  }

  async copyToClipboard(text, button) {
    try {
      await navigator.clipboard.writeText(text)
      
      // Visual feedback
      const originalText = button.textContent
      button.textContent = '✓ Copied!'
      button.classList.add('copied')
      
      setTimeout(() => {
        button.textContent = originalText
        button.classList.remove('copied')
      }, 2000)
    } catch (err) {
      console.error('Failed to copy:', err)
      alert('Failed to copy to clipboard')
    }
  }
}
