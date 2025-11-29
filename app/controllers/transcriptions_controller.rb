class TranscriptionsController < ApplicationController
    require 'httparty'
    skip_before_action :verify_authenticity_token, only: [:create]

    # GET /transcribe
    def transcribe
    end


    # POST /transcriptions
    # receives `audio` file (multipart) and optional `client_transcript` (string)
    def create
        Rails.logger.info "=== Transcription Request ==="
        Rails.logger.info "Audio present: #{params[:audio].present?}"
        Rails.logger.info "Client transcript: #{params[:client_transcript]}"

        t = Transcription.create!(status: 'processing')

        if params[:audio].present?
            uploaded = params[:audio]
            filename = uploaded.original_filename
            filepath = Rails.root.join('tmp', "upload_#{t.id}_#{filename}")
            File.open(filepath, 'wb') { |f| f.write(uploaded.read) }
            t.update!(audio_filename: filename)

            begin
                raw_text = transcribe_with_huggingface(filepath)
                # If server transcription is empty/failed, use client-side transcript
                if raw_text.blank? && params[:client_transcript].present?
                    raw_text = params[:client_transcript]
                    Rails.logger.info "Using client-side transcript as fallback"
                end
            rescue => e
                Rails.logger.error "Transcription error: #{e.message}"
                # Fallback to client transcript on error
                raw_text = params[:client_transcript] || ''
                Rails.logger.info "Using client-side transcript due to error"
            ensure
                File.delete(filepath) if File.exist?(filepath)
            end

            t.update!(raw_text: raw_text)
        else
            t.update!(raw_text: params[:client_transcript] || '')
        end

        t.update!(status: 'done')
        
        Rails.logger.info "Final raw_text: #{t.raw_text}"

        # Generate summary if text is available
        summary_text = ''
        if t.raw_text.present?
            begin
                summary_text = summarize_with_openapi(t.raw_text)
                Rails.logger.info "Summary generated: #{summary_text}"
            rescue => e
                Rails.logger.error "Summary error: #{e.message}"
                summary_text = "Summary unavailable: #{e.message}"
            end
        end

        render json: { 
            id: t.id, 
            text: t.raw_text,
            final_text: t.raw_text,
            summary: summary_text
        }
    end


    # GET /summary/:id
    def summary
        t = Transcription.find(params[:id])

        if t.raw_text.blank?
            respond_to do |format|
                format.html { render plain: "No transcription available to summarize", status: 400 }
                format.json { render json: { error: "No transcription available to summarize" }, status: 400 }
            end
            return
        end

        # Call your summarizer method here
        summary_text = summarize_with_openapi(t.raw_text)

        respond_to do |format|
            format.html  # Renders summary.html.erb
            format.json {
                render json: {
                    id: t.id,
                    transcription: t.raw_text,
                    summary: summary_text
                }
            }
        end
    end


    private
    def openai_api_key
        ENV['OPENAI_API_KEY'] || Rails.application.credentials.dig(:openai, :api_key)
    end


    # Audio transcription using Ollama (via Whisper model if available)
    def transcribe_with_huggingface(filepath)
        # Ollama doesn't support audio transcription directly
        # We rely on the browser's Web Speech API for transcription
        # This method returns empty to use client-side transcript
        
        Rails.logger.warn "Server-side transcription skipped - using client-side Web Speech API transcript"
        
        # If you want server-side transcription, you can:
        # 1. Use OpenAI Whisper API (paid)
        # 2. Use Deepgram API (has free tier)
        # 3. Use AssemblyAI (has free tier)
        # 4. Run Whisper locally with Python
        
        # Return empty to fallback to client transcript
        return ""
    end



    def summarize_with_openapi(text)
        return '' if text.blank?
        
        # For very short texts, return as-is
        if text.length < 50
            return text
        end
        
        # Try Ollama (local AI) first - FREE and FAST!
        begin
            Rails.logger.info "Attempting Ollama summarization..."
            
            url = "http://localhost:11434/api/generate"
            
            payload = {
                model: "llama3.2",
                prompt: "Summarize the following text in 2-3 concise sentences:\n\n#{text}",
                stream: false
            }

            response = HTTParty.post(
                url,
                headers: {
                    "Content-Type" => "application/json"
                },
                body: payload.to_json,
                timeout: 30
            )

            Rails.logger.info "Ollama Response Code: #{response.code}"

            if response.code == 200
                data = JSON.parse(response.body)
                summary = data["response"]
                if summary.present?
                    Rails.logger.info "Ollama summary successful"
                    return summary.strip
                end
            else
                Rails.logger.error "Ollama failed: #{response.code} - #{response.body[0..200]}"
            end
        rescue Errno::ECONNREFUSED
            Rails.logger.warn "Ollama is not running. Start it with: ollama serve"
        rescue => e
            Rails.logger.error "Ollama error: #{e.message}"
        end
        
        # Try OpenAI as fallback (if configured)
        if openai_api_key.present?
            begin
                Rails.logger.info "Attempting OpenAI summarization..."
                
                url = "https://api.openai.com/v1/chat/completions"
                
                payload = {
                    model: "gpt-3.5-turbo",
                    messages: [
                        {
                            role: "system",
                            content: "You are a helpful assistant that creates concise summaries."
                        },
                        {
                            role: "user",
                            content: "Summarize this in 2-3 sentences: #{text}"
                        }
                    ],
                    temperature: 0.7,
                    max_tokens: 150
                }

                response = HTTParty.post(
                    url,
                    headers: {
                        "Authorization" => "Bearer #{openai_api_key}",
                        "Content-Type" => "application/json"
                    },
                    body: payload.to_json,
                    timeout: 30
                )

                Rails.logger.info "OpenAI Response Code: #{response.code}"

                if response.code == 200
                    data = JSON.parse(response.body)
                    summary = data.dig("choices", 0, "message", "content")
                    if summary.present?
                        Rails.logger.info "OpenAI summary successful"
                        return summary.strip
                    end
                else
                    Rails.logger.error "OpenAI failed: #{response.code} - #{response.body[0..200]}"
                end
            rescue => e
                Rails.logger.error "OpenAI error: #{e.message}"
            end
        end
        
        # Fallback: Simple extractive summary
        Rails.logger.info "Using simple extractive summary"
        
        # Clean the text
        clean_text = text.gsub(/\s+/, ' ').strip
        
        # If text has sentences, extract key sentences
        sentences = clean_text.split(/[.!?]+/).map(&:strip).reject(&:empty?)
        
        if sentences.length <= 2
            # Already short, return as-is
            return clean_text
        else
            # Take first and last sentence for context
            summary = "#{sentences.first}. #{sentences.last}."
            return summary
        end
    end

end