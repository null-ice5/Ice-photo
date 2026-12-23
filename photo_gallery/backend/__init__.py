"""Backend package for the local photo gallery application."""

from .app_logo import (
    build_app_icon,
    get_app_icon_svg,
    get_logo_mark_svg,
    get_logo_svg,
    get_sidebar_logo_data_uri,
)
from .database import GalleryDatabase
from .gallery_model import GalleryModel, is_supported_image_file
from .scanner import FolderScanner, SUPPORTED_EXTENSIONS
from .single_instance import (
    DEFAULT_SERVER_NAME,
    SingleInstanceServer,
    try_forward_to_primary,
)
from .thumb_provider import ThumbnailProvider
from .win_backdrop import WinBackdropController

__all__ = [
    "build_app_icon",
    "get_app_icon_svg",
    "get_logo_mark_svg",
    "get_logo_svg",
    "get_sidebar_logo_data_uri",
    "GalleryDatabase",
    "GalleryModel",
    "is_supported_image_file",
    "FolderScanner",
    "SUPPORTED_EXTENSIONS",
    "DEFAULT_SERVER_NAME",
    "SingleInstanceServer",
    "try_forward_to_primary",
    "ThumbnailProvider",
    "WinBackdropController",
]
