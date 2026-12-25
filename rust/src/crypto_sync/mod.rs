//! Anonymous Device Key generation & ChaCha20-Poly1305 authenticated encrypted backups.

use base64::engine::general_purpose::STANDARD as B64;
use base64::Engine as _;
use chacha20poly1305::aead::{Aead, KeyInit};
use chacha20poly1305::{ChaCha20Poly1305, Key, Nonce};
use rand::RngCore;
use sha2::{Digest, Sha256};

/// Generates a random 256-bit anonymous Device Key encoded as 64 lowercase hex characters.
pub fn generate_device_key() -> String {
    let mut bytes = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut bytes);
    hex::encode(bytes)
}

fn derive_key(raw_key: &str) -> [u8; 32] {
    if let Ok(decoded) = hex::decode(raw_key.trim()) {
        if decoded.len() == 32 {
            let mut out = [0u8; 32];
            out.copy_from_slice(&decoded);
            return out;
        }
    }
    let mut hasher = Sha256::new();
    hasher.update(raw_key.as_bytes());
    let digest = hasher.finalize();
    let mut out = [0u8; 32];
    out.copy_from_slice(&digest);
    out
}

/// Encrypts a JSON backup payload with ChaCha20-Poly1305 and returns `base64(nonce || ciphertext)`.
pub fn encrypt_backup(plaintext: &str, device_key: &str) -> Result<String, String> {
    let key_bytes = derive_key(device_key);
    let cipher = ChaCha20Poly1305::new(Key::from_slice(&key_bytes));
    let mut nonce_bytes = [0u8; 12];
    rand::thread_rng().fill_bytes(&mut nonce_bytes);
    let ciphertext = cipher
        .encrypt(Nonce::from_slice(&nonce_bytes), plaintext.as_bytes())
        .map_err(|e| format!("Backup encryption failed: {e}"))?;
    let mut combined = Vec::with_capacity(12 + ciphertext.len());
    combined.extend_from_slice(&nonce_bytes);
    combined.extend_from_slice(&ciphertext);
    Ok(B64.encode(combined))
}

/// Decrypts a backup produced by [`encrypt_backup`].
pub fn decrypt_backup(ciphertext_b64: &str, device_key: &str) -> Result<String, String> {
    let combined = B64
        .decode(ciphertext_b64.trim())
        .map_err(|e| format!("Invalid backup encoding: {e}"))?;
    if combined.len() <= 12 {
        return Err("Encrypted backup payload is truncated".to_string());
    }
    let (nonce_bytes, ct) = combined.split_at(12);
    let key_bytes = derive_key(device_key);
    let cipher = ChaCha20Poly1305::new(Key::from_slice(&key_bytes));
    let pt = cipher
        .decrypt(Nonce::from_slice(nonce_bytes), ct)
        .map_err(|e| format!("Backup decryption failed (wrong key or tampered data): {e}"))?;
    String::from_utf8(pt).map_err(|e| format!("Backup is not valid UTF-8: {e}"))
}
