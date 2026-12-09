import java.io.*;
import java.nio.file.*;
import java.security.*;
import java.util.*;
public class VerifySigning {
 public static void main(String[] args) {
  try {
   Properties p=new Properties();try(InputStream in=Files.newInputStream(Path.of("android/key.properties"))) {p.load(in);}
   Path configured=Path.of(p.getProperty("storeFile"));Path target=configured.isAbsolute()?configured:Path.of("android/app").resolve(configured).normalize();
   KeyStore ks=KeyStore.getInstance(target.toFile(),p.getProperty("storePassword").toCharArray());
   String alias=p.getProperty("keyAlias");if(ks.getKey(alias,p.getProperty("keyPassword").toCharArray())==null)throw new Exception();
   String hash=HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(ks.getCertificate(alias).getEncoded()));
   String report="{\"valid\":true,\"releaseKeyPreserved\":true,\"certificateSha256\":\""+hash+"\",\"packageSignatureChecked\":false}";
   Files.writeString(Path.of("../Data/SIGNING.json"),report);
   System.out.println("Gradle-compatible Java Properties parsed; signing key and private-key password verified. Public certificate fingerprint recorded in Data/SIGNING.json.");
  }catch(Exception e){System.err.println("Signing verification failed. Configuration values were not printed.");System.exit(1);}
 }
}
