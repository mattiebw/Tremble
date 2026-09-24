//
// This file was auto-generated using the following command:
//
// jai modules/zip/generate.jai - -compile
//



ZIP_ENABLE_INFLATE :: 1;

ZIP_ENABLE_DEFLATE :: 1;

ZIP_HAVE_SYMLINK :: 0;

ZIP_DEFAULT_COMPRESSION_LEVEL :: 6;

ZIP_ENOINIT :: -1;
ZIP_EINVENTNAME :: -2;
ZIP_ENOENT :: -3;
ZIP_EINVMODE :: -4;
ZIP_EINVLVL :: -5;
ZIP_ENOSUP64 :: -6;
ZIP_EMEMSET :: -7;
ZIP_EWRTENT :: -8;
ZIP_ETDEFLINIT :: -9;
ZIP_EINVIDX :: -10;
ZIP_ENOHDR :: -11;
ZIP_ETDEFLBUF :: -12;
ZIP_ECRTHDR :: -13;
ZIP_EWRTHDR :: -14;
ZIP_EWRTDIR :: -15;
ZIP_EOPNFILE :: -16;
ZIP_EINVENTTYPE :: -17;
ZIP_EMEMNOALLOC :: -18;
ZIP_ENOFILE :: -19;
ZIP_ENOPERM :: -20;
ZIP_EOOMEM :: -21;
ZIP_EINVZIPNAME :: -22;
ZIP_EMKDIR :: -23;
ZIP_ESYMLINK :: -24;
ZIP_ECLSZIP :: -25;
ZIP_ECAPSIZE :: -26;
ZIP_EFSEEK :: -27;
ZIP_EFREAD :: -28;
ZIP_EFWRITE :: -29;
ZIP_ERINIT :: -30;
ZIP_EWINIT :: -31;
ZIP_EWRINIT :: -32;
ZIP_EINVAL :: -33;
ZIP_ENORITER :: -34;
ZIP_ECHKDIR :: -35;
ZIP_EPASSWD :: -36;
ZIP_NERRORS :: 37;

/**
* Looks up the error message string corresponding to an error number.
* @param errnum error number
* @return error message string corresponding to errnum or NULL if error is
* not found.
*/
zip_strerror :: (errnum: s32) -> *u8 #foreign zip;

/**
* @struct zip_t
*
* This data structure is used throughout the library to represent zip archive
* - forward declaration.
*/
zip_t :: struct {}

/**
* Opens zip archive with compression level using the given mode.
*
* @param zipname zip archive file name.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'a': appends to an existing archive.
*
* @return the zip archive handler or NULL on error
*/
zip_open :: (zipname: *u8, level: s32, mode: u8) -> *zip_t #foreign zip;

/**
* Opens zip archive with compression level using the given mode.
* The function additionally returns @param errnum -
*
* @param zipname zip archive file name.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'a': appends to an existing archive.
* @param errnum 0 on success, negative number (< 0) on error.
*
* @return the zip archive handler or NULL on error
*/
zip_openwitherror :: (zipname: *u8, level: s32, mode: u8, errnum: *s32) -> *zip_t #foreign zip;

/**
* Opens zip archive with a password for encryption/decryption using
* Traditional PKWARE Encryption.
*
* @param zipname zip archive file name.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode ('r', 'w', 'a').
* @param password the password for encryption (write) or decryption (read).
*        Pass NULL for no encryption.
*
* @return the zip archive handler or NULL on error
*/
zip_open_with_password :: (zipname: *u8, level: s32, mode: u8, password: *u8) -> *zip_t #foreign zip;

/**
* Opens zip archive with a password, additionally returning an error code.
*
* @param zipname zip archive file name.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode ('r', 'w', 'a').
* @param password the password for encryption (write) or decryption (read).
*        Pass NULL for no encryption.
* @param errnum 0 on success, negative number (< 0) on error.
*
* @return the zip archive handler or NULL on error
*/
zip_open_with_password_and_error :: (zipname: *u8, level: s32, mode: u8, password: *u8, errnum: *s32) -> *zip_t #foreign zip;

/**
* Closes the zip archive, releases resources - always finalize.
*
* @param zip zip archive handler.
*/
zip_close :: (zip: *zip_t) -> void #foreign zip;

/**
* Determines if the archive has a zip64 end of central directory headers.
*
* @param zip zip archive handler.
*
* @return the return code - 1 (true), 0 (false), negative number (< 0) on
*         error.
*/
zip_is64 :: (zip: *zip_t) -> s32 #foreign zip;

/**
* Returns the offset in the stream where the zip header is located.
*
* @param zip zip archive handler.
* @param offset zip header offset.
*
* @return the return code - 0 if successful, negative number (< 0) on error.
*/
zip_offset :: (zip: *zip_t, offset: *u64) -> s32 #foreign zip;

/**
* Opens an entry by name in the zip archive.
*
* For zip archive opened in 'w' or 'a' mode the function will append
* a new entry. In readonly mode the function tries to locate the entry
* in global dictionary.
*
* @param zip zip archive handler.
* @param entryname an entry name in local dictionary.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_open :: (zip: *zip_t, entryname: *u8) -> s32 #foreign zip;

/**
* Opens an entry by name in the zip archive.
*
* For zip archive opened in 'w' or 'a' mode the function will append
* a new entry. In readonly mode the function tries to locate the entry
* in global dictionary (case sensitive).
*
* @param zip zip archive handler.
* @param entryname an entry name in local dictionary (case sensitive).
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_opencasesensitive :: (zip: *zip_t, entryname: *u8) -> s32 #foreign zip;

/**
* Opens a new entry by index in the zip archive.
*
* This function is only valid if zip archive was opened in 'r' (readonly)
* mode.
*
* @param zip zip archive handler.
* @param index index in local dictionary.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_openbyindex :: (zip: *zip_t, index: u64) -> s32 #foreign zip;

/**
* Closes a zip entry, flushes buffer and releases resources.
*
* @param zip zip archive handler.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_close :: (zip: *zip_t) -> s32 #foreign zip;

/**
* Returns a local name of the current zip entry.
*
* The main difference between user's entry name and local entry name
* is optional relative path.
* Following .ZIP File Format Specification - the path stored MUST not contain
* a drive or device letter, or a leading slash.
* All slashes MUST be forward slashes '/' as opposed to backwards slashes '\'
* for compatibility with Amiga and UNIX file systems etc.
*
* @param zip: zip archive handler.
*
* @return the pointer to the current zip entry name, or NULL on error.
*/
zip_entry_name :: (zip: *zip_t) -> *u8 #foreign zip;

/**
* Returns an index of the current zip entry.
*
* @param zip zip archive handler.
*
* @return the index on success, negative number (< 0) on error.
*/
zip_entry_index :: (zip: *zip_t) -> s64 #foreign zip;

/**
* Determines if the current zip entry is a directory entry.
*
* @param zip zip archive handler.
*
* @return the return code - 1 (true), 0 (false), negative number (< 0) on
*         error.
*/
zip_entry_isdir :: (zip: *zip_t) -> s32 #foreign zip;

/**
* Determines if the current zip entry is a symlink.
*
* @param zip zip archive handler.
*
* @return the return code - 1 (true), 0 (false), negative number (< 0) on
*         error.
*/
zip_entry_issymlink :: (zip: *zip_t) -> s32 #foreign zip;

/**
* Returns the uncompressed size of the current zip entry.
* Alias for zip_entry_uncomp_size (for backward compatibility).
*
* @param zip zip archive handler.
*
* @return the uncompressed size in bytes.
*/
zip_entry_size :: (zip: *zip_t) -> u64 #foreign zip;

/**
* Returns the uncompressed size of the current zip entry.
*
* @param zip zip archive handler.
*
* @return the uncompressed size in bytes.
*/
zip_entry_uncomp_size :: (zip: *zip_t) -> u64 #foreign zip;

/**
* Returns the compressed size of the current zip entry.
*
* @param zip zip archive handler.
*
* @return the compressed size in bytes.
*/
zip_entry_comp_size :: (zip: *zip_t) -> u64 #foreign zip;

/**
* Returns CRC-32 checksum of the current zip entry.
*
* @param zip zip archive handler.
*
* @return the CRC-32 checksum.
*/
zip_entry_crc32 :: (zip: *zip_t) -> u32 #foreign zip;

/**
* Returns byte offset of the current zip entry
* in the archive's central directory.
*
* @param zip zip archive handler.
*
* @return the offset in bytes.
*/
zip_entry_dir_offset :: (zip: *zip_t) -> u64 #foreign zip;

/**
* Returns the current zip entry's local header file offset in bytes.
*
* @param zip zip archive handler.
*
* @return the entry's local header file offset in bytes.
*/
zip_entry_header_offset :: (zip: *zip_t) -> u64 #foreign zip;

/**
* Compresses an input buffer for the current zip entry.
*
* @param zip zip archive handler.
* @param buf input buffer.
* @param bufsize input buffer size (in bytes).
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_write :: (zip: *zip_t, buf: *void, bufsize: u64) -> s32 #foreign zip;

/**
* Compresses a file for the current zip entry.
*
* @param zip zip archive handler.
* @param filename input file.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_fwrite :: (zip: *zip_t, filename: *u8) -> s32 #foreign zip;

/**
* Extracts the current zip entry into output buffer.
*
* The function allocates sufficient memory for a output buffer.
*
* @param zip zip archive handler.
* @param buf output buffer.
* @param bufsize output buffer size (in bytes).
*
* @note remember to release memory allocated for a output buffer.
*       for large entries, please take a look at zip_entry_extract function.
*
* @return the return code - the number of bytes actually read on success.
*         Otherwise a negative number (< 0) on error.
*/
zip_entry_read :: (zip: *zip_t, buf: **void, bufsize: *u64) -> s64 #foreign zip;

/**
* Extracts the current zip entry into a memory buffer using no memory
* allocation.
*
* @param zip zip archive handler.
* @param buf preallocated output buffer.
* @param bufsize output buffer size (in bytes).
*
* @note ensure supplied output buffer is large enough.
*       zip_entry_size function (returns uncompressed size for the current
*       entry) can be handy to estimate how big buffer is needed.
*       For large entries, please take a look at zip_entry_extract function.
*
* @return the return code - the number of bytes actually read on success.
*         Otherwise a negative number (< 0) on error (e.g. bufsize is not
* large enough).
*/
zip_entry_noallocread :: (zip: *zip_t, buf: *void, bufsize: u64) -> s64 #foreign zip;

/**
* Extracts the part of the current zip entry into a memory buffer using no
* memory allocation for the buffer.
*
* @param zip zip archive handler.
* @param offset the offset of the entry (in bytes).
* @param size requested number of bytes (in bytes).
* @param buf preallocated output buffer.
*
* @note the iterator api uses an allocation to create its state
* @note each call will iterate from the start of the entry
*
* @return the return code - the number of bytes actually read on success.
*         Otherwise a negative number (< 0) on error (e.g. offset is too
* large).
*/
zip_entry_noallocreadwithoffset :: (zip: *zip_t, offset: u64, size: u64, buf: *void) -> s64 #foreign zip;

/**
* Extracts the current zip entry into output file.
*
* @param zip zip archive handler.
* @param filename output file.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_fread :: (zip: *zip_t, filename: *u8) -> s32 #foreign zip;

/**
* Extracts the current zip entry using a callback function (on_extract).
*
* @param zip zip archive handler.
* @param on_extract callback function.
* @param arg opaque pointer (optional argument, which you can pass to the
*        on_extract callback)
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_entry_extract :: (zip: *zip_t, on_extract: #type (arg: *void, offset: u64, data: *void, size: u64) -> u64 #c_call, arg: *void) -> s32 #foreign zip;

/**
* Returns the number of all entries (files and directories) in the zip
* archive.
*
* @param zip zip archive handler.
*
* @return the return code - the number of entries on success, negative number
*         (< 0) on error.
*/
zip_entries_total :: (zip: *zip_t) -> s64 #foreign zip;

/**
* Deletes zip archive entries.
*
* @param zip zip archive handler.
* @param entries array of zip archive entries to be deleted.
* @param len the number of entries to be deleted.
* @return the number of deleted entries, or negative number (< 0) on error.
*/
zip_entries_delete :: (zip: *zip_t, entries: **u8, len: u64) -> s64 #foreign zip;

/**
* Deletes zip archive entries.
*
* @param zip zip archive handler.
* @param entries array of zip archive entries indices to be deleted.
* @param len the number of entries to be deleted.
* @return the number of deleted entries, or negative number (< 0) on error.
*/
zip_entries_deletebyindex :: (zip: *zip_t, entries: *u64, len: u64) -> s64 #foreign zip;

/**
* Extracts a zip archive stream into directory.
*
* If on_extract is not NULL, the callback will be called after
* successfully extracted each zip entry.
* Returning a negative value from the callback will cause abort and return an
* error. The last argument (void *arg) is optional, which you can use to pass
* data to the on_extract callback.
*
* @param stream zip archive stream.
* @param size stream size.
* @param dir output directory.
* @param on_extract on extract callback.
* @param arg opaque pointer.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_stream_extract :: (stream: *u8, size: u64, dir: *u8, on_extract: #type (filename: *u8, arg: *void) -> s32 #c_call, arg: *void) -> s32 #foreign zip;

/**
* Opens zip archive stream into memory.
*
* @param stream zip archive stream.
* @param size stream size.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'd': deletes entries from an existing archive. The caller
*               retains ownership of the stream buffer. Use
*               zip_stream_copy() to obtain the modified archive.
*
* @return the zip archive handler or NULL on error
*/
zip_stream_open :: (stream: *u8, size: u64, level: s32, mode: u8) -> *zip_t #foreign zip;

/**
* Opens zip archive stream into memory with a password.
*
* @param stream zip archive stream.
* @param size stream size.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode ('r', 'w', 'd').
* @param password the password for encryption/decryption. Pass NULL for none.
*
* @return the zip archive handler or NULL on error
*/
zip_stream_open_with_password :: (stream: *u8, size: u64, level: s32, mode: u8, password: *u8) -> *zip_t #foreign zip;

/**
* Opens zip archive stream into memory.
* The function additionally returns @param errnum -
*
* @param stream zip archive stream.
* @param size stream size.*
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'd': deletes entries from an existing archive. The caller
*               retains ownership of the stream buffer. Use
*               zip_stream_copy() to obtain the modified archive.
* @param errnum 0 on success, negative number (< 0) on error.
*
* @return the zip archive handler or NULL on error
*/
zip_stream_openwitherror :: (stream: *u8, size: u64, level: s32, mode: u8, errnum: *s32) -> *zip_t #foreign zip;

/**
* Copy zip archive stream output buffer.
*
* @param zip zip archive handler.
* @param buf output buffer. User should free buf.
* @param bufsize output buffer size (in bytes).
*
* @return copy size
*/
zip_stream_copy :: (zip: *zip_t, buf: **void, bufsize: *u64) -> s64 #foreign zip;

/**
* Close zip archive releases resources.
*
* @param zip zip archive handler.
*
* @return
*/
zip_stream_close :: (zip: *zip_t) -> void #foreign zip;

/**
* Opens zip archive from existing FILE stream with compression level using
* the given mode. The stream will not be closed when calling zip_close.
*
* @param stream C FILE stream.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode. This mode should be equivalent to the mode
* provided when opening the file.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'a': appends to an existing archive.
*
* @return the zip archive handler or NULL on error
*/
zip_cstream_open :: (stream: *FILE, level: s32, mode: u8) -> *zip_t #foreign zip;

/**
* Opens zip archive from existing FILE stream with compression level using
* the given mode. The function additionally returns @param errnum - The
* stream will not be closed when calling zip_close.
*
* @param stream C FILE stream.
* @param level compression level (0-9 are the standard zlib-style levels).
* @param mode file access mode.
*        - 'r': opens a file for reading/extracting (the file must exists).
*        - 'w': creates an empty file for writing.
*        - 'a': appends to an existing archive.
* @param errnum 0 on success, negative number (< 0) on error.
*
* @return the zip archive handler or NULL on error
*/
zip_cstream_openwitherror :: (stream: *FILE, level: s32, mode: u8, errnum: *s32) -> *zip_t #foreign zip;

/**
* Closes the zip archive, releases resources - always finalize.
* This function is an alias for zip_close function.
*
* @param zip zip archive handler.
*/
zip_cstream_close :: (zip: *zip_t) -> void #foreign zip;

/**
* Creates a new archive and puts files into a single zip archive.
*
* @param zipname zip archive file.
* @param filenames input files.
* @param len: number of input files.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_create :: (zipname: *u8, filenames: **u8, len: u64) -> s32 #foreign zip;

/**
* Extracts a zip archive file into directory.
*
* If on_extract_entry is not NULL, the callback will be called after
* successfully extracted each zip entry.
* Returning a negative value from the callback will cause abort and return an
* error. The last argument (void *arg) is optional, which you can use to pass
* data to the on_extract_entry callback.
*
* @param zipname zip archive file.
* @param dir output directory.
* @param on_extract_entry on extract callback.
* @param arg opaque pointer.
*
* @return the return code - 0 on success, negative number (< 0) on error.
*/
zip_extract :: (zipname: *u8, dir: *u8, on_extract_entry: #type (filename: *u8, arg: *void) -> s32 #c_call, arg: *void) -> s32 #foreign zip;

#scope_file


FILE :: void;

#if OS == .WINDOWS {
    zip :: #library "windows/zip";
} else #if OS == .LINUX {
    zip :: #library "linux/zip";
} else #if OS == .MACOS {
    zip :: #library "macos/zip";
} else #if OS == .ANDROID {
    #if CPU == .X64 {
        zip :: #library "android/x64/zip";
    } else #if CPU == .ARM64 {
        zip :: #library "android/arm64/zip";
    }
} else #if OS == .PS5 {
    zip :: #library "ps5/zip";
} else #if OS == .NN_SWITCH2 {
    #if CPU == .X64 {
        zip :: #library "windows/zip";
    } else #if CPU == .ARM64 {
        zip :: #library "switch2/zip";
    }
} else {
    #assert false;
}

