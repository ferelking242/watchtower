use flutter_rust_bridge::frb;
use image::{DynamicImage, GenericImageView, ImageFormat, Pixel};
use std::io::Cursor;

/// Two pixels share a colour when every channel is within this distance. JPEG
/// re-encoding leaves a few levels of noise on a flat margin, so an exact match
/// would never crop anything.
const BORDER_TOLERANCE: u8 = 12;

/// Never crop a page below this size, and never keep less than this share of
/// its area. Together they stop a blank page from collapsing to a sliver while
/// still letting a sparse page (one panel on a large flat background) lose its
/// margins.
const MIN_KEPT_PX: u32 = 16;
const MIN_KEPT_AREA_PERCENT: u32 = 1;

fn pixels_match(left: &[u8], right: &[u8]) -> bool {
    left.len() == right.len()
        && left
            .iter()
            .zip(right.iter())
            .all(|(left, right)| left.abs_diff(*right) <= BORDER_TOLERANCE)
}

/// Colour of the page margin, sampled at the four corners.
///
/// A page whose corners disagree (full-bleed art, two-page spread) has no
/// single margin colour, so it is left untouched: cropping it with one corner's
/// colour would eat the art on the other side.
fn border_colour(image: &DynamicImage) -> Option<Vec<u8>> {
    let (width, height) = image.dimensions();
    let corners = [
        image.get_pixel(0, 0),
        image.get_pixel(width - 1, 0),
        image.get_pixel(0, height - 1),
        image.get_pixel(width - 1, height - 1),
    ];
    let reference = corners[0].channels().to_vec();
    if corners
        .iter()
        .all(|corner| pixels_match(corner.channels(), &reference))
    {
        Some(reference)
    } else {
        None
    }
}

fn row_is_margin(image: &DynamicImage, y: u32, border: &[u8]) -> bool {
    (0..image.width()).all(|x| pixels_match(image.get_pixel(x, y).channels(), border))
}

fn column_is_margin(image: &DynamicImage, x: u32, top: u32, bottom: u32, border: &[u8]) -> bool {
    (top..=bottom).all(|y| pixels_match(image.get_pixel(x, y).channels(), border))
}

/// Removes the flat margins of a page.
///
/// The margin colour comes from the four corners; then complete rows and
/// columns of that colour are dropped from each edge until the first row or
/// column that holds anything else. Only whole edges are examined, so art of
/// any colour (a white hand on a black page, black line art on white) is never
/// touched. The previous implementation ignored every white, black or
/// transparent pixel *wherever it was*: it deleted the white hand while keeping
/// the grey-ish margin, which is exactly the blank band plus missing content
/// users saw.
///
/// Returns the input bytes unchanged when the image cannot be decoded, has no
/// single margin colour, is already tight, or would be cropped to a sliver.
fn crop_image(image: Vec<u8>) -> Vec<u8> {
    let mut decoded = match image::load_from_memory(image.as_slice()) {
        Ok(decoded) => decoded,
        Err(_) => return image,
    };

    let (width, height) = decoded.dimensions();
    if width < 2 || height < 2 {
        return image;
    }
    let Some(border) = border_colour(&decoded) else {
        return image;
    };

    let mut top = 0;
    let mut bottom = height - 1;
    let mut left = 0;
    let mut right = width - 1;

    while top < bottom && row_is_margin(&decoded, top, &border) {
        top += 1;
    }
    while bottom > top && row_is_margin(&decoded, bottom, &border) {
        bottom -= 1;
    }
    while left < right && column_is_margin(&decoded, left, top, bottom, &border) {
        left += 1;
    }
    while right > left && column_is_margin(&decoded, right, top, bottom, &border) {
        right -= 1;
    }

    let cropped_width = right - left + 1;
    let cropped_height = bottom - top + 1;
    if left == 0 && top == 0 && cropped_width == width && cropped_height == height {
        return image;
    }
    if cropped_width < MIN_KEPT_PX
        || cropped_height < MIN_KEPT_PX
        || cropped_width * cropped_height * 100 < width * height * MIN_KEPT_AREA_PERCENT
    {
        return image;
    }

    let cropped = decoded.crop(left, top, cropped_width, cropped_height);
    let mut image_data: Vec<u8> = Vec::new();
    if cropped
        .write_to(&mut Cursor::new(&mut image_data), ImageFormat::Png)
        .is_err()
    {
        return image;
    }
    image_data
}

#[frb(sync)]
pub fn process_crop_image(image: Vec<u8>) -> Vec<u8> {
    crop_image(image)
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{Rgb, RgbImage};

    fn encode(image: &RgbImage) -> Vec<u8> {
        let mut bytes = Vec::new();
        DynamicImage::ImageRgb8(image.clone())
            .write_to(&mut Cursor::new(&mut bytes), ImageFormat::Png)
            .unwrap();
        bytes
    }

    fn decode(bytes: &[u8]) -> (u32, u32) {
        image::load_from_memory(bytes).unwrap().dimensions()
    }

    #[test]
    fn removes_flat_margins_and_keeps_the_art() {
        let mut page = RgbImage::from_pixel(100, 200, Rgb([0, 0, 0]));
        for y in 60..140 {
            for x in 30..70 {
                page.put_pixel(x, y, Rgb([255, 255, 255]));
            }
        }
        assert_eq!(decode(&crop_image(encode(&page))), (40, 80));
    }

    #[test]
    fn keeps_white_art_on_a_dark_page() {
        let mut page = RgbImage::from_pixel(100, 200, Rgb([0, 0, 0]));
        for y in 90..110 {
            for x in 40..60 {
                page.put_pixel(x, y, Rgb([255, 255, 255]));
            }
        }
        assert_eq!(decode(&crop_image(encode(&page))), (20, 20));
    }

    #[test]
    fn keeps_a_page_whose_corners_disagree() {
        let page = RgbImage::from_fn(100, 200, |x, y| {
            if (x + y) % 2 == 0 {
                Rgb([10, 20, 30])
            } else {
                Rgb([200, 210, 220])
            }
        });
        assert_eq!(decode(&crop_image(encode(&page))), (100, 200));
    }

    #[test]
    fn leaves_a_blank_page_alone() {
        let page = RgbImage::from_pixel(100, 200, Rgb([255, 255, 255]));
        assert_eq!(decode(&crop_image(encode(&page))), (100, 200));
    }

    #[test]
    fn returns_undecodable_bytes_unchanged() {
        let bytes = vec![1, 2, 3, 4];
        assert_eq!(crop_image(bytes.clone()), bytes);
    }
}
