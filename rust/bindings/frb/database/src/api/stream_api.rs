//! Encrypts and decrypts files piece by piece, so that their size does not matter. Any part of an
//! encrypted file can also be opened on its own, so that a document can be shown while the rest of it
//! is still in the cloud.
//!
//! Files are encrypted with libsodium's `crypto_secretstream_xchacha20poly1305`, in chunks of 4 MiB.
//! That is meant to be read from the beginning, as the nonce of a chunk depends on the MACs of all
//! chunks before it. Whoever knows those MACs can start anywhere.

use std::fs::File;
use std::io::{self, Read, Write};

use chacha20::cipher::{KeyIvInit, StreamCipher, StreamCipherSeek};
use chacha20::{ChaCha20, R20, hchacha};
use vault_core::crypto::stream::{
    DECRYPTION_CHUNK_SIZE, Decryptor, ENCRYPTION_CHUNK_SIZE, Encryptor,
};
use vault_core::crypto::{Header, Key};
use flutter_rust_bridge::frb;
use poly1305::Poly1305;
use poly1305::universal_hash::{KeyInit, UniversalHash};
use subtle::ConstantTimeEq;

const KEY: usize = 32;
const HEADER: usize = 24;
const SUBKEY_INPUT: usize = 16;
const TAIL: usize = 8;
const MAC: usize = 16;
const BLOCK: usize = 64;
const OVERHEAD: usize = 1 + MAC;
const TAG_FINAL: u8 = 3;

#[frb(non_opaque)]
#[derive(Debug)]
pub enum FileCryptError {
    /// There is no room for the result on this phone.
    NoSpace,
    /// The file was changed or cut off, or the key is not its own.
    Damaged,
    Other {
        message: String,
    },
}

impl From<io::Error> for FileCryptError {
    fn from(error: io::Error) -> Self {
        if error.kind() == io::ErrorKind::StorageFull {
            Self::NoSpace
        } else {
            Self::Other {
                message: error.to_string(),
            }
        }
    }
}

/// What is needed to decrypt a file again, besides its key.
pub struct FileSeal {
    pub header: Vec<u8>,
    /// See [`decrypt_stream_chunk`]. Empty for files of a single chunk.
    pub macs: Vec<u8>,
}

/// Reads until `buffer` is full or the file ends.
fn fill(source: &mut impl Read, buffer: &mut Vec<u8>, size: usize) -> io::Result<()> {
    buffer.clear();
    source.take(size as u64).read_to_end(buffer)?;
    Ok(())
}

fn key_of(key: &[u8]) -> Result<Key, FileCryptError> {
    let key: [u8; KEY] = key.try_into().map_err(|_| FileCryptError::Damaged)?;
    Ok(Key::from_bytes(key))
}

/// Encrypts the file at `source` into a new file at `target`.
pub fn encrypt_file(
    source: String,
    target: String,
    key: Vec<u8>,
) -> Result<FileSeal, FileCryptError> {
    let mut input = File::open(source)?;
    let mut output = File::create(target)?;
    let mut encryptor = Encryptor::new(&key_of(&key)?);
    let header = encryptor.header().as_bytes().to_vec();
    let mut macs = Vec::new();
    let mut chunk = Vec::with_capacity(ENCRYPTION_CHUNK_SIZE);
    let mut next = Vec::with_capacity(ENCRYPTION_CHUNK_SIZE);
    fill(&mut input, &mut chunk, ENCRYPTION_CHUNK_SIZE)?;
    loop {
        // Only the last chunk is marked as such, so the one after it has to be known.
        fill(&mut input, &mut next, ENCRYPTION_CHUNK_SIZE)?;
        let is_last = next.is_empty();
        let sealed = encryptor
            .push(&chunk, is_last)
            .map_err(|_| FileCryptError::Damaged)?;
        output.write_all(&sealed)?;
        if is_last {
            break;
        }
        macs.extend_from_slice(&sealed[sealed.len() - MAC..][..TAIL]);
        std::mem::swap(&mut chunk, &mut next);
    }
    output.sync_all()?;
    Ok(FileSeal { header, macs })
}

/// Decrypts the file at `source` into a new file at `target`.
pub fn decrypt_file(
    source: String,
    target: String,
    key: Vec<u8>,
    header: Vec<u8>,
) -> Result<(), FileCryptError> {
    let header: [u8; HEADER] = header.try_into().map_err(|_| FileCryptError::Damaged)?;
    let mut input = File::open(source)?;
    let mut output = File::create(target)?;
    let mut decryptor = Decryptor::new(&Header::from_bytes(header), &key_of(&key)?);
    let mut chunk = Vec::with_capacity(DECRYPTION_CHUNK_SIZE);
    loop {
        fill(&mut input, &mut chunk, DECRYPTION_CHUNK_SIZE)?;
        if chunk.is_empty() {
            break;
        }
        let (data, _) = decryptor
            .pull(&chunk)
            .map_err(|_| FileCryptError::Damaged)?;
        output.write_all(&data)?;
    }
    decryptor.finish().map_err(|_| FileCryptError::Damaged)?;
    output.flush()?;
    Ok(())
}

/// A decrypted chunk of a file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StreamChunk {
    pub data: Vec<u8>,
    /// Whether the file ends here. Otherwise it was cut off.
    pub is_last: bool,
}

/// Decrypts chunk number `index`, and checks that nobody changed it.
///
/// `macs` are the first 8 bytes of the MACs of all chunks before it, one after the other. The MAC of
/// a chunk is its last 16 bytes. Returns nothing if any of this does not belong together.
pub fn decrypt_stream_chunk(
    key: Vec<u8>,
    header: Vec<u8>,
    macs: Vec<u8>,
    index: u32,
    chunk: Vec<u8>,
) -> Option<StreamChunk> {
    open(&key, &header, &macs, index, chunk)
}

fn open(
    key: &[u8],
    header: &[u8],
    macs: &[u8],
    index: u32,
    mut chunk: Vec<u8>,
) -> Option<StreamChunk> {
    let key: &[u8; KEY] = key.try_into().ok()?;
    let header: &[u8; HEADER] = header.try_into().ok()?;
    let before = usize::try_from(index).ok()?;
    if macs.len() != before.checked_mul(TAIL)? || chunk.len() < OVERHEAD {
        return None;
    }

    let mut nonce = [0_u8; 4 + TAIL];
    nonce[..4].copy_from_slice(&index.checked_add(1)?.to_le_bytes());
    nonce[4..].copy_from_slice(&header[SUBKEY_INPUT..]);
    for mac in macs.chunks_exact(TAIL) {
        for (byte, with) in nonce[4..].iter_mut().zip(mac) {
            *byte ^= with;
        }
    }
    let mut subkey_input = [0_u8; SUBKEY_INPUT];
    subkey_input.copy_from_slice(&header[..SUBKEY_INPUT]);
    let subkey = hchacha::<R20>(&(*key).into(), &subkey_input.into());
    let mut cipher = ChaCha20::new(&subkey, &nonce.into());

    let mac = chunk.split_off(chunk.len() - MAC);
    let mut first = [0_u8; BLOCK];
    cipher.apply_keystream(&mut first);
    let mut mac_key = [0_u8; KEY];
    mac_key.copy_from_slice(&first[..KEY]);
    let mut poly = Poly1305::new(&mac_key.into());

    let mut tag = [0_u8; BLOCK];
    tag[0] = chunk[0];
    cipher.apply_keystream(&mut tag);
    let is_last = tag[0] == TAG_FINAL;
    // The MAC is over the encrypted tag, together with the rest of its block.
    tag[0] = chunk[0];

    let message = chunk.get_mut(1..)?;
    let length = message.len();
    // The same as in libsodium, whose padding is not the usual one.
    let padding = length % MAC;
    let mut end = Vec::with_capacity(MAC * 3);
    let whole = length - length % MAC;
    end.extend_from_slice(&message[whole..]);
    end.resize(end.len() + padding, 0);
    end.extend_from_slice(&0_u64.to_le_bytes());
    end.extend_from_slice(&u64::try_from(BLOCK + length).ok()?.to_le_bytes());

    poly.update_padded(&tag);
    poly.update_padded(&message[..whole]);
    let expected = poly.compute_unpadded(&end);
    if !bool::from(expected.as_slice().ct_eq(&mac)) {
        return None;
    }

    cipher.try_seek(2 * BLOCK as u64).ok()?;
    cipher.apply_keystream(message);
    chunk.remove(0);
    Some(StreamChunk {
        data: chunk,
        is_last,
    })
}

#[cfg(test)]
#[expect(clippy::unwrap_used, reason = "A failed test should stop")]
mod tests {
    use super::*;

    fn encrypted(sizes: &[usize]) -> (Vec<u8>, Vec<u8>, Vec<Vec<u8>>, Vec<Vec<u8>>) {
        let key = Key::from_bytes([7; KEY]);
        let mut encryptor = Encryptor::new(&key);
        let header = encryptor.header().as_bytes().to_vec();
        let mut plain = Vec::new();
        let mut chunks = Vec::new();
        for (i, size) in sizes.iter().enumerate() {
            let data: Vec<u8> = (0..*size).map(|j| (i * 31 + j) as u8).collect();
            chunks.push(encryptor.push(&data, i + 1 == sizes.len()).unwrap());
            plain.push(data);
        }
        (vec![7; KEY], header, plain, chunks)
    }

    fn macs(chunks: &[Vec<u8>]) -> Vec<u8> {
        chunks
            .iter()
            .flat_map(|chunk| chunk[chunk.len() - MAC..][..TAIL].to_vec())
            .collect()
    }

    #[test]
    fn opens_every_chunk_on_its_own() {
        for size in [0, 1, 15, 16, 17, 31, 63, 64, 65, 1000, 4096, 100_003] {
            let (key, header, plain, chunks) = encrypted(&[size, size + 5, 32, size]);
            for i in (0..chunks.len()).rev() {
                let opened = open(
                    &key,
                    &header,
                    &macs(&chunks[..i]),
                    i as u32,
                    chunks[i].clone(),
                );
                assert_eq!(
                    opened,
                    Some(StreamChunk {
                        data: plain[i].clone(),
                        is_last: i == 3,
                    }),
                    "size {size}, chunk {i}"
                );
            }
        }
    }

    #[test]
    fn refuses_what_was_changed_or_moved() {
        let (key, header, _, chunks) = encrypted(&[100, 100, 100]);
        let before = macs(&chunks[..1]);
        assert!(open(&key, &header, &before, 1, chunks[1].clone()).is_some());
        for at in [0, 1, 50, 100, 101, 116] {
            let mut changed = chunks[1].clone();
            changed[at] ^= 1;
            assert_eq!(open(&key, &header, &before, 1, changed), None, "byte {at}");
        }
        assert_eq!(open(&key, &header, &before, 1, chunks[2].clone()), None);
        assert_eq!(open(&key, &header, &[0; 8], 1, chunks[1].clone()), None);
        assert_eq!(open(&key, &header, &[], 1, chunks[1].clone()), None);
        assert_eq!(
            open(&[1; KEY], &header, &before, 1, chunks[1].clone()),
            None
        );
        assert_eq!(open(&key, &header, &[], 0, vec![1; 5]), None);
    }

    #[test]
    fn files_come_back_the_same() {
        let folder = std::env::temp_dir().join(format!("stream-api-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        let path = |name: &str| folder.join(name).to_str().unwrap().to_owned();
        let key = vec![9; KEY];
        let chunk = ENCRYPTION_CHUNK_SIZE;
        for size in [0, 1, chunk - 1, chunk, chunk + 1, 2 * chunk, 3 * chunk + 77] {
            let plain: Vec<u8> = (0..size).map(|i| (i % 251) as u8).collect();
            std::fs::write(path("plain"), &plain).unwrap();
            let seal = encrypt_file(path("plain"), path("sealed"), key.clone()).unwrap();
            decrypt_file(
                path("sealed"),
                path("back"),
                key.clone(),
                seal.header.clone(),
            )
            .unwrap();
            assert!(std::fs::read(path("back")).unwrap() == plain, "size {size}");

            // Every chunk opens on its own with what was returned.
            let sealed = std::fs::read(path("sealed")).unwrap();
            let chunks: Vec<_> = sealed.chunks(DECRYPTION_CHUNK_SIZE).collect();
            assert_eq!(seal.macs.len(), (chunks.len() - 1) * TAIL);
            for (i, part) in chunks.iter().enumerate().rev() {
                let opened = open(
                    &key,
                    &seal.header,
                    &seal.macs[..i * TAIL],
                    i as u32,
                    part.to_vec(),
                )
                .unwrap();
                assert_eq!(opened.is_last, i + 1 == chunks.len());
                assert!(opened.data == plain[i * chunk..(i * chunk + opened.data.len())]);
            }
            if chunks.len() > 1 {
                std::fs::write(path("cut"), &sealed[..DECRYPTION_CHUNK_SIZE]).unwrap();
                assert!(matches!(
                    decrypt_file(path("cut"), path("back"), key.clone(), seal.header),
                    Err(FileCryptError::Damaged)
                ));
            }
        }
        std::fs::remove_dir_all(folder).unwrap();
    }
}
