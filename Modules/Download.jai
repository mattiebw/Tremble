init_global_curl :: () -> bool
{
    globalCurl := curl_easy_init();
    return globalCurl != null;
}

shutdown_global_curl :: ()
{
    if globalCurl
        curl_easy_cleanup(globalCurl);
}

Write_Callback_Function :: #type (contents: *u8, count: u64, size: u64, file: *File) -> u64 #c_call;
Progress_Callback_Function :: #type (clientp: *void, dltotal: s64, dlnow: s64, ultotal: s64, ulnow: s64) -> s32 #c_call;

// Copied from download.jai example from Curl module.
// Curl expects a C function, that's why we have to use #c_call, and since #c_call doesn't provide a context and JAI function need it, we push_context
write_callback :: (contents: *u8, count: u64, size: u64, file: *File) -> u64 #c_call {
    total_size := count * size;
    push_context {
        file_write(file, contents, cast(s64) total_size);
    }

    return total_size;
}

progress_callback :: (clientp: *void, dltotal: s64, dlnow: s64, ultotal: s64, ulnow: s64) -> s32 #c_call {
    if dltotal <= 0 {
        return 0; // total size unknown (e.g. server didn't send Content-Length); nothing sensible to show yet
    }

    percent := cast(float) dlnow / cast(float) dltotal * 100.0;

    push_context {
        lastPercentChars := cast(*s32) clientp;
        for 0 .. lastPercentChars.*
            print("\x08 \x08"); // Erase the last percentage characters
        
        percentStr := tprint("%", formatFloat(percent, trailing_width=1));
        print_color("%\%", percentStr, color = .GREEN);
        lastPercentChars.* = xx percentStr.count;
    }

    return 0; // returning non-zero aborts the transfer
}

download_file :: 
    (optionalCurl: *CURL,
    url: string, 
    destPath: string, 
    writeCallback: Write_Callback_Function, 
    progressCallback: Progress_Callback_Function, 
    $PrintProgress: bool = false) 
        -> success: bool, error: string
{
    file, success := file_open(destPath, for_writing = true);
    if !success
        return false, tprint("Failed to open file: '%'", destPath);
    defer file_close(file);
    return download_file(optionalCurl, url, file, PrintProgress);
}

download_file :: 
    (optionalCurl: *CURL,
    url: string, 
    dest: File, 
    writeCallback: Write_Callback_Function, 
    progressCallback: Progress_Callback_Function = null,
    lastPercentCharCount: *s32 = null,
    $PrintProgress: bool = false) 
        -> success: bool, error: string
{
    curl := ifx optionalCurl then optionalCurl else globalCurl;

    curl_easy_setopt(curl, .SSL_OPTIONS, CURLSSLOPT_NATIVE_CA);
    curl_easy_setopt(curl, .URL, temp_c_string(url));
    curl_easy_setopt(curl, .FOLLOWLOCATION, 1);
    curl_easy_setopt(curl, .MAXREDIRS, 10);
    curl_easy_setopt(curl, .FAILONERROR, 1);
    curl_easy_setopt(curl, .WRITEFUNCTION, ifx writeCallback != null then writeCallback else write_callback);
    curl_easy_setopt(curl, .WRITEDATA, *file);

    #if PrintProgress
    {
        assert(lastPercentCharCount != null, "If PrintProgress is true, lastPercentCharCount cannot be null.");
        curl_easy_setopt(curl, .NOPROGRESS, 0);
        curl_easy_setopt(curl, .XFERINFOFUNCTION, ifx progressCallback != null then progressCallback else progress_callback);
        curl_easy_setopt(curl, .XFERINFODATA, lastPercentCharCount);
    }

    res := curl_easy_perform(curl);
    if res != 0
        return false, curl_easy_strerror(res);

    return true, "";
}

#scope_file

globalCurl: *CURL;

#import "Basic";
#import "Curl";
#import "File";
#import "Print_Color";
