require 'rails_helper'

RSpec.describe TranscriptionsController, type: :controller do
  describe "GET #transcribe" do
    it "returns a successful response" do
      get :transcribe
      expect(response).to be_successful
    end
  end

  describe "POST #create" do
    context "with client transcript only" do
      it "creates a new transcription with client transcript" do
        expect {
          post :create, params: { client_transcript: "Hello world" }
        }.to change(Transcription, :count).by(1)
        
        expect(response).to have_http_status(:success)
        json_response = JSON.parse(response.body)
        expect(json_response['final_text']).to eq("Hello world")
      end
    end

    context "with audio file" do
      let(:audio_file) do
        fixture_file_upload('test_audio.webm', 'audio/webm')
      end

      it "creates a new transcription with audio file" do
        allow_any_instance_of(TranscriptionsController).to receive(:transcribe_with_huggingface).and_return("")
        
        expect {
          post :create, params: { 
            audio: audio_file,
            client_transcript: "Test transcription"
          }
        }.to change(Transcription, :count).by(1)
        
        expect(response).to have_http_status(:success)
        json_response = JSON.parse(response.body)
        expect(json_response['final_text']).to eq("Test transcription")
      end
    end

    context "with summarization" do
      before do
        allow_any_instance_of(TranscriptionsController).to receive(:summarize_with_openapi).and_return("This is a summary")
      end

      it "includes a summary in the response" do
        post :create, params: { client_transcript: "This is a longer text that needs to be summarized for testing purposes" }
        
        json_response = JSON.parse(response.body)
        expect(json_response['summary']).to eq("This is a summary")
      end
    end

    context "when summarization fails" do
      before do
        allow_any_instance_of(TranscriptionsController).to receive(:summarize_with_openapi).and_raise(StandardError.new("API Error"))
      end

      it "returns an error message in summary" do
        post :create, params: { client_transcript: "Test text" }
        
        json_response = JSON.parse(response.body)
        expect(json_response['summary']).to include("Summary unavailable")
      end
    end
  end

  describe "GET #summary" do
    let(:transcription) { Transcription.create!(raw_text: "Test transcription", status: 'done') }

    context "when transcription exists with text" do
      before do
        allow_any_instance_of(TranscriptionsController).to receive(:summarize_with_openapi).and_return("Test summary")
      end

      it "returns the summary" do
        get :summary, params: { id: transcription.id }
        
        expect(response).to have_http_status(:success)
        json_response = JSON.parse(response.body)
        expect(json_response['summary']).to eq("Test summary")
        expect(json_response['transcription']).to eq("Test transcription")
      end
    end

    context "when transcription has no text" do
      let(:empty_transcription) { Transcription.create!(raw_text: "", status: 'done') }

      it "returns an error" do
        get :summary, params: { id: empty_transcription.id }
        
        expect(response).to have_http_status(:bad_request)
        json_response = JSON.parse(response.body)
        expect(json_response['error']).to eq("No transcription available to summarize")
      end
    end
  end

  describe "private methods" do
    describe "#summarize_with_openapi" do
      let(:controller_instance) { TranscriptionsController.new }

      context "with Ollama running" do
        before do
          stub_request(:post, "http://localhost:11434/api/generate")
            .to_return(
              status: 200,
              body: { response: "Ollama generated summary" }.to_json,
              headers: { 'Content-Type' => 'application/json' }
            )
        end

        it "returns Ollama summary" do
          summary = controller_instance.send(:summarize_with_openapi, "This is a long text to summarize for testing purposes")
          expect(summary).to eq("Ollama generated summary")
        end
      end

      context "when Ollama is not running" do
        before do
          stub_request(:post, "http://localhost:11434/api/generate")
            .to_raise(Errno::ECONNREFUSED)
        end

        it "falls back to extractive summary" do
          summary = controller_instance.send(:summarize_with_openapi, "First sentence. Second sentence. Third sentence.")
          # For 3 sentences, extractive summary returns the first 2
          expect(summary).to include("First sentence")
        end
      end

      context "with short text" do
        it "returns the text as-is" do
          short_text = "Short text"
          summary = controller_instance.send(:summarize_with_openapi, short_text)
          expect(summary).to eq(short_text)
        end
      end
    end

    describe "#transcribe_with_huggingface" do
      let(:controller_instance) { TranscriptionsController.new }
      let(:filepath) { Rails.root.join('tmp', 'test_audio.webm') }

      it "returns empty string and logs a warning" do
        expect(Rails.logger).to receive(:warn).with(/Server-side transcription skipped/)
        result = controller_instance.send(:transcribe_with_huggingface, filepath)
        expect(result).to eq("")
      end
    end
  end
end
