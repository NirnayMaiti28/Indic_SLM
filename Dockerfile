# Hugging Face Spaces & Production Dockerfile for Indic Climate Stance Detection SLM
FROM python:3.11-slim

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=7860 \
    HF_LOCAL_FILES_ONLY=false \
    HOME=/home/user \
    HF_HOME=/home/user/app/.cache/huggingface \
    TORCH_HOME=/home/user/app/.cache/torch \
    PATH=/home/user/.local/bin:$PATH

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    curl \
    git \
    && rm -rf /var/lib/apt/lists/*

# Create non-root user required by Hugging Face Spaces (UID 1000)
RUN useradd -m -u 1000 user

# Set up working directory and cache directories
WORKDIR $HOME/app
RUN mkdir -p $HOME/app/.cache/huggingface $HOME/app/.cache/torch $HOME/app/models/student && \
    chown -R user:user $HOME

USER user

# Upgrade pip and install PyTorch CPU build first to keep image compact
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir torch --index-url https://download.pytorch.org/whl/cpu

# Copy dependencies and install
COPY --chown=user:user requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Pre-cache base MuRIL encoder & tokenizer in image for fast Cloud Run / container cold starts
RUN python -c "from transformers import AutoModel, AutoTokenizer; AutoTokenizer.from_pretrained('google/muril-base-cased'); AutoModel.from_pretrained('google/muril-base-cased', use_safetensors=True)"

# Copy application modules and configurations
COPY --chown=user:user config.yaml .
COPY --chown=user:user pyproject.toml .
COPY --chown=user:user src/ ./src/
COPY --chown=user:user backend/ ./backend/

# Copy the trained student SLM checkpoint (409 KB)
COPY --chown=user:user models/student/lora_adapter_kd.pt ./models/student/lora_adapter_kd.pt

# Copy production frontend build for integrated SPA serving
COPY --chown=user:user frontend/dist/ ./frontend/dist/

# Expose default port
EXPOSE 7860

# Start FastAPI application listening on dynamic $PORT (8080 on Cloud Run, 7860 on HF Spaces)
CMD ["sh", "-c", "python -m uvicorn backend.main:app --host 0.0.0.0 --port ${PORT:-7860}"]
