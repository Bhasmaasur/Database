use thiserror::Error;

pub type MlResult<T> = Result<T, MlError>;

#[derive(Debug, Error)]
pub enum MlError {
    #[error("invalid request: {0}")]
    InvalidRequest(String),
    #[error("decode error: {0}")]
    Decode(String),
    // A deterministic per-image failure that should not be retried.
    #[error("image processing error: {0}")]
    Image(String),
    #[error("preprocess error: {0}")]
    Preprocess(String),
    #[error("onnx runtime error: {0}")]
    Ort(String),
    #[error("corrupt model: {0}")]
    CorruptModel(String),
    #[error("postprocess error: {0}")]
    Postprocess(String),
    #[error("runtime error: {0}")]
    Runtime(String),
}

impl From<image::ImageError> for MlError {
    fn from(value: image::ImageError) -> Self {
        MlError::Decode(value.to_string())
    }
}

impl From<vault_image::ImageError> for MlError {
    fn from(value: vault_image::ImageError) -> Self {
        match value {
            vault_image::ImageError::Decode(message) => MlError::Decode(message),
            vault_image::ImageError::TooLarge(error) => MlError::Decode(error.to_string()),
            vault_image::ImageError::Postprocess(message) => MlError::Image(message),
        }
    }
}
