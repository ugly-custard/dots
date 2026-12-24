pragma Singleton

import Quickshell
import qs.modules.common.functions

Singleton {
    // Formats
    readonly property list<string> validImageTypes: ["jpeg", "png", "webp", "tiff", "svg"]
    readonly property list<string> validImageExtensions: ["jpg", "jpeg", "png", "webp", "avif", "bmp", "tif", "tiff", "svg"]

    function isValidImageByName(name: string): bool {
        const lower = (name || "").toLowerCase();
        return validImageExtensions.some(t => lower.endsWith(`.${t}`));
    }

    readonly property list<string> validVideoExtensions: ["mp4", "webm", "mkv", "avi", "mov"]

    function isVideo(path: string): bool {
        const lower = (path || "").toLowerCase();
        return validVideoExtensions.some(t => lower.endsWith(`.${t}`));
    }

    // What to show where only a picture can be: a video's first frame, saved
    // by switchwall.sh (its video_still) under the same name.
    function stillFor(path: string): string {
        if (!isVideo(path)) return path || "";
        return `${Directories.videoStills}/${Qt.md5(FileUtils.trimFileProtocol(path))}.jpg`;
    }

    // Thumbnails
    // https://specifications.freedesktop.org/thumbnail-spec/latest/directory.html
    readonly property var thumbnailSizes: ({
        "normal": 128,
        "large": 256,
        "x-large": 512,
        "xx-large": 1024
    })
    function thumbnailSizeNameForDimensions(width: int, height: int): string {
        const sizeNames = Object.keys(thumbnailSizes);
        for(let i = 0; i < sizeNames.length; i++) {
            const sizeName = sizeNames[i];
            const maxSize = thumbnailSizes[sizeName];
            if (width <= maxSize && height <= maxSize) return sizeName;
        }
        return "xx-large";
    }
}
