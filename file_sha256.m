function hash = file_sha256(fileName)
%FILE_SHA256 Return the uppercase SHA-256 digest of a local file.

validateattributes(fileName,{'char','string'},{'scalartext'},mfilename,'fileName');
fileName=char(fileName);
assert(isfile(fileName),'Cannot hash missing file: %s',fileName);

messageDigest=javaMethod('getInstance', ...
    'java.security.MessageDigest','SHA-256');
javaFile=javaObject('java.io.File',fileName);
bytes=javaMethod('readAllBytes','java.nio.file.Files',javaFile.toPath());
digest=typecast(messageDigest.digest(bytes),'uint8');
hash=upper(reshape(dec2hex(digest,2).',1,[]));
end
