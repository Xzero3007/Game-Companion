//! The passive tree's pictures for the build planner: the game's skill
//! icons, frames and glowing motifs as Path of Building Community's GitHub
//! holds them (texture arrays, zstd-packed DDS). Each file is fetched once
//! when the tree is first shown, turned into one PNG sheet of small tiles
//! and kept in ~/.cache/game-companion/poe2/tree; never asked again. Until
//! they are there (or without a network) the tree is drawn plain.

use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::time::Duration;

/// The version of Path of Building the engine is pinned to as well
/// (tools/pob2/fetch.sh): the tree's data names the pictures by their place
/// in these files.
const ART: &str = "https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/fe64d19f40608af7595d4a737441c7651aa33e2f/src/TreeData/1_0/";

/// A file of pictures: which size of them is kept (each file holds every
/// picture at halved sizes too), and whether they are cut round.
struct Sheet {
    file: &'static str,
    halved: u32,
    round: bool,
}

/// In the order the engine numbers them (`SHEETS` in pob_engine.lua).
const SHEETS: [Sheet; 9] = [
    Sheet { file: "skills_64_64_BC1.dds.zst", halved: 0, round: true },
    Sheet { file: "skills_128_128_BC1.dds.zst", halved: 1, round: true },
    Sheet { file: "group-background_112_112_BC7.dds.zst", halved: 0, round: false },
    Sheet { file: "group-background_160_164_BC7.dds.zst", halved: 0, round: false },
    Sheet { file: "group-background_168_172_BC7.dds.zst", halved: 0, round: false },
    Sheet { file: "group-background_216_216_BC7.dds.zst", halved: 0, round: false },
    Sheet { file: "group-background_228_232_BC7.dds.zst", halved: 0, round: false },
    Sheet { file: "jewel-sockets_160_164_BC7.dds.zst", halved: 1, round: false },
    Sheet { file: "mastery-active-effect_784_776_BC7.dds.zst", halved: 2, round: false },
];
/// Tiles side by side in a sheet (PassiveTree.qml counts the same).
const COLUMNS: usize = 16;
/// The largest file unpacked is about 55 MB.
const UNPACKED_MOST: u64 = 96 * 1024 * 1024;

fn sheet_path(i: usize) -> Option<PathBuf> {
    let version = ART.rsplit('/').nth(4)?.get(..8)?;
    Some(crate::poe2::icon_dir()?.parent()?.join("tree").join(format!("{version}-{i}.png")))
}

/// The kept sheets with their tiles' sizes, or None while any is missing.
pub fn kept() -> Option<Vec<(PathBuf, u32, u32)>> {
    (0..SHEETS.len())
        .map(|i| {
            let path = sheet_path(i).filter(|p| p.is_file())?;
            let (w, h) = tile_size(&SHEETS[i]);
            Some((path, w, h))
        })
        .collect()
}

/// A sheet's tile size, from the file's name.
fn tile_size(s: &Sheet) -> (u32, u32) {
    let mut numbers = s.file.split('_').filter_map(|p| p.parse::<u32>().ok());
    let (w, h) = (numbers.next().unwrap_or(0), numbers.next().unwrap_or(0));
    (w >> s.halved, h >> s.halved)
}

/// Fetches and unpacks what is missing (about 20 MB the first time).
pub fn fetch() -> Result<(), String> {
    for (i, sheet) in SHEETS.iter().enumerate() {
        let path = sheet_path(i).ok_or("no cache folder")?;
        if path.is_file() {
            continue;
        }
        let config = format!(
            "fail\nsilent\nshow-error\nproto = \"=https\"\nmax-time = 180\nconnect-timeout = 10\nmax-filesize = 33554432\nurl = {}\n",
            crate::streams::curl_quote(&format!("{ART}{}", sheet.file))
        );
        let packed = crate::streams::curl_with(&["-q"], &config, Duration::from_secs(185))?;
        make_sheet(&packed, sheet, &path).map_err(|e| format!("{}: {e}", sheet.file))?;
    }
    Ok(())
}

fn make_sheet(packed: &[u8], sheet: &Sheet, path: &Path) -> Result<(), String> {
    let mut dds = Vec::new();
    ruzstd::decoding::StreamingDecoder::new(packed)
        .map_err(|e| e.to_string())?
        .take(UNPACKED_MOST)
        .read_to_end(&mut dds)
        .map_err(|e| e.to_string())?;
    let (w, h, pixels) = tiles(&dds, sheet)?;
    crate::poe2_files::write_whole(path, &png(w, h, &pixels)?)
}

/// A DDS texture array's pictures side by side as RGBA: width, height, pixels.
fn tiles(dds: &[u8], sheet: &Sheet) -> Result<(usize, usize, Vec<u8>), String> {
    let word = |at: usize| dds.get(at..at + 4).map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]])).ok_or("too short");
    if dds.get(..4) != Some(b"DDS ") || dds.get(84..88) != Some(b"DX10") {
        return Err("not a texture array".into());
    }
    let (h, w, mips, format, count) = (word(12)?, word(16)?, word(28)?, word(128)?, word(140)? as usize);
    // BC1 (71) has 8 bytes for each 4x4 block, BC7 (98) 16.
    let block = match format {
        71 => 8,
        98 => 16,
        _ => return Err(format!("format {format}")),
    };
    if w == 0 || h == 0 || w > 2048 || h > 2048 || !(1..=2048).contains(&count) || sheet.halved >= mips || mips > 12 {
        return Err("unexpected size".into());
    }
    let bytes = |level: u32| ((w >> level).max(1).div_ceil(4) * (h >> level).max(1).div_ceil(4) * block) as usize;
    let one: usize = (0..mips).map(bytes).sum();
    let before: usize = (0..sheet.halved).map(bytes).sum();
    let (tw, th) = ((w >> sheet.halved) as usize, (h >> sheet.halved) as usize);
    let (sw, sh) = (tw * COLUMNS, th * count.div_ceil(COLUMNS));
    let mut out = vec![0u8; sw * sh * 4];
    let mut tile = vec![0u32; tw * th];
    for n in 0..count {
        let from = 148 + n * one + before;
        let data = dds.get(from..from + bytes(sheet.halved)).ok_or("too short")?;
        if block == 8 {
            texture2ddecoder::decode_bc1(data, tw, th, &mut tile)?;
        } else {
            texture2ddecoder::decode_bc7(data, tw, th, &mut tile)?;
        }
        let (ox, oy) = ((n % COLUMNS) * tw, (n / COLUMNS) * th);
        for y in 0..th {
            for x in 0..tw {
                // The decoder's pixels are BGRA words.
                let [b, g, r, mut a] = tile[y * tw + x].to_le_bytes();
                if sheet.round {
                    let (dx, dy) = (x as f32 + 0.5 - tw as f32 / 2.0, y as f32 + 0.5 - th as f32 / 2.0);
                    a = ((tw as f32 / 2.0 - dx.hypot(dy)).clamp(0.0, 1.0) * f32::from(a)) as u8;
                }
                let at = ((oy + y) * sw + ox + x) * 4;
                out[at..at + 4].copy_from_slice(&[r, g, b, a]);
            }
        }
    }
    Ok((sw, sh, out))
}

/// The pixels (RGBA) as a PNG.
fn png(w: usize, h: usize, pixels: &[u8]) -> Result<Vec<u8>, String> {
    let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::fast());
    for row in pixels.chunks_exact(w * 4) {
        // Each row as the difference to the pixel before: packs well, reads fast.
        let mut line = Vec::with_capacity(row.len() + 1);
        line.push(1);
        line.extend(row.iter().enumerate().map(|(i, v)| if i < 4 { *v } else { v.wrapping_sub(row[i - 4]) }));
        z.write_all(&line).map_err(|e| e.to_string())?;
    }
    let data = z.finish().map_err(|e| e.to_string())?;
    let mut out = b"\x89PNG\r\n\x1a\n".to_vec();
    let mut chunk = |kind: &[u8; 4], body: &[u8]| {
        out.extend((body.len() as u32).to_be_bytes());
        let mut crc = flate2::Crc::new();
        crc.update(kind);
        crc.update(body);
        out.extend(kind);
        out.extend(body);
        out.extend(crc.sum().to_be_bytes());
    };
    let mut head = Vec::new();
    head.extend((w as u32).to_be_bytes());
    head.extend((h as u32).to_be_bytes());
    head.extend([8, 6, 0, 0, 0]);
    chunk(b"IHDR", &head);
    chunk(b"IDAT", &data);
    chunk(b"IEND", b"");
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A made-up array of `count` BC1 pictures of 8x8 with one halved size,
    /// each in one colour (RGB565).
    fn array(colours: &[u16]) -> Vec<u8> {
        let mut d = vec![0u8; 148];
        d[..4].copy_from_slice(b"DDS ");
        d[84..88].copy_from_slice(b"DX10");
        for (at, v) in [(12, 8u32), (16, 8), (28, 2), (128, 71), (140, colours.len() as u32)] {
            d[at..at + 4].copy_from_slice(&v.to_le_bytes());
        }
        for c in colours {
            for _ in 0..5 {
                d.extend(c.to_le_bytes());
                d.extend([0; 6]);
            }
        }
        d
    }

    #[test]
    fn a_texture_array_becomes_a_sheet() {
        let sheet = Sheet { file: "x_8_8_BC1.dds.zst", halved: 1, round: false };
        assert_eq!(tile_size(&sheet), (4, 4));
        let (w, h, px) = tiles(&array(&[0xF800, 0x001F]), &sheet).unwrap();
        assert_eq!((w, h), (64, 4));
        assert_eq!(&px[..4], [255, 0, 0, 255]);
        assert_eq!(&px[16..20], [0, 0, 255, 255]);
        assert_eq!(&px[32..36], [0, 0, 0, 0]);
        let round = Sheet { file: "x_8_8_BC1.dds.zst", halved: 0, round: true };
        let (w, _, px) = tiles(&array(&[0xF800]), &round).unwrap();
        assert_eq!((px[3], px[(4 * w + 4) * 4 + 3]), (0, 255));
        assert!(png(w, 8, &px).unwrap().starts_with(b"\x89PNG"));
    }

    #[test]
    fn broken_files_are_refused() {
        let sheet = Sheet { file: "x_8_8_BC1.dds.zst", halved: 0, round: false };
        assert!(tiles(b"DDS ", &sheet).is_err());
        assert!(tiles(&array(&[1, 2])[..170], &sheet).is_err());
        assert!(tiles(&[0; 400], &sheet).is_err());
    }

    #[test]
    fn the_pictures_come_from_path_of_building_only() {
        assert!(ART.starts_with("https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/"));
        // The engine's tree data and the pictures are of the same version.
        let pin = include_str!("../tools/pob2/fetch.sh").lines().find_map(|l| l.strip_prefix("COMMIT=")).unwrap();
        assert!(ART.contains(pin), "{pin}");
        assert_eq!(SHEETS.iter().map(tile_size).collect::<Vec<_>>()[7..], [(80, 82), (196, 194)]);
    }
}
