package com.maksimrossiev.fnfgodot;

import android.content.res.AssetFileDescriptor;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.graphics.Point;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import android.provider.DocumentsContract.Document;
import android.provider.DocumentsContract.Root;
import android.provider.DocumentsProvider;
import android.webkit.MimeTypeMap;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.util.Collections;
import java.util.LinkedList;

/**
 * Shows the game's external files dir (Android/data/<package>/files, with the mods folder) as its own root
 * "FNF Godot" in the system Files app (Storage Access Framework). Same idea as funkin.provider.DataFolderProvider
 * in FunkinCrew/Funkin (itself based on Termux' provider); adds renameDocument and keeps every access inside
 * the base directory. Everything else in the game is GDScript.
 */
public class DataFolderProvider extends DocumentsProvider {
  private static File BASE_DIR;
  private static String BASE_DIR_PATH;

  private static final String[] DEFAULT_ROOT_PROJECTION = new String[] {
    Root.COLUMN_ROOT_ID, Root.COLUMN_MIME_TYPES, Root.COLUMN_FLAGS, Root.COLUMN_ICON, Root.COLUMN_TITLE,
    Root.COLUMN_SUMMARY, Root.COLUMN_DOCUMENT_ID, Root.COLUMN_AVAILABLE_BYTES
  };

  private static final String[] DEFAULT_DOCUMENT_PROJECTION = new String[] {
    Document.COLUMN_DOCUMENT_ID, Document.COLUMN_MIME_TYPE, Document.COLUMN_DISPLAY_NAME,
    Document.COLUMN_LAST_MODIFIED, Document.COLUMN_FLAGS, Document.COLUMN_SIZE
  };

  @Override
  public boolean onCreate() {
    BASE_DIR = getContext().getExternalFilesDir(null); // creates Android/data/<package>/files
    if (BASE_DIR == null) return false;
    new File(BASE_DIR, "mods").mkdirs();
    try {
      BASE_DIR_PATH = BASE_DIR.getCanonicalPath();
    } catch (IOException e) {
      BASE_DIR_PATH = BASE_DIR.getAbsolutePath();
    }
    return true;
  }

  @Override
  public Cursor queryRoots(String[] projection) {
    final MatrixCursor result = new MatrixCursor(projection != null ? projection : DEFAULT_ROOT_PROJECTION);
    if (BASE_DIR == null) return result;
    final MatrixCursor.RowBuilder row = result.newRow();
    row.add(Root.COLUMN_ROOT_ID, getDocIdForFile(BASE_DIR));
    row.add(Root.COLUMN_DOCUMENT_ID, getDocIdForFile(BASE_DIR));
    row.add(Root.COLUMN_SUMMARY, "mods");
    row.add(Root.COLUMN_FLAGS, Root.FLAG_SUPPORTS_CREATE | Root.FLAG_SUPPORTS_SEARCH | Root.FLAG_SUPPORTS_IS_CHILD | Root.FLAG_LOCAL_ONLY);
    row.add(Root.COLUMN_TITLE, "FNF Godot");
    row.add(Root.COLUMN_MIME_TYPES, "*/*");
    row.add(Root.COLUMN_AVAILABLE_BYTES, BASE_DIR.getFreeSpace());
    int icon = iconRes();
    if (icon != 0) row.add(Root.COLUMN_ICON, icon);
    return result;
  }

  private int iconRes() {
    try {
      String pkg = getContext().getPackageName();
      int id = getContext().getResources().getIdentifier("icon", "mipmap", pkg);
      return id != 0 ? id : getContext().getApplicationInfo().icon;
    } catch (Exception e) {
      return 0;
    }
  }

  @Override
  public Cursor queryDocument(String documentId, String[] projection) throws FileNotFoundException {
    final MatrixCursor result = new MatrixCursor(projection != null ? projection : DEFAULT_DOCUMENT_PROJECTION);
    includeFile(result, documentId, null);
    return result;
  }

  @Override
  public Cursor queryChildDocuments(String parentDocumentId, String[] projection, String sortOrder) throws FileNotFoundException {
    final MatrixCursor result = new MatrixCursor(projection != null ? projection : DEFAULT_DOCUMENT_PROJECTION);
    File parent = getFileForDocId(parentDocumentId);
    File[] children = null;
    try {
      children = parent.listFiles();
    } catch (SecurityException e) {
      children = null;
    }
    if (children != null) {
      for (File file : children) includeFile(result, null, file);
    }
    return result;
  }

  @Override
  public ParcelFileDescriptor openDocument(String documentId, String mode, CancellationSignal signal) throws FileNotFoundException {
    return ParcelFileDescriptor.open(getFileForDocId(documentId), ParcelFileDescriptor.parseMode(mode));
  }

  @Override
  public AssetFileDescriptor openDocumentThumbnail(String documentId, Point sizeHint, CancellationSignal signal) throws FileNotFoundException {
    final File file = getFileForDocId(documentId);
    final ParcelFileDescriptor pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY);
    return new AssetFileDescriptor(pfd, 0, file.length());
  }

  @Override
  public String createDocument(String parentDocumentId, String mimeType, String displayName) throws FileNotFoundException {
    File parentFile = getFileForDocId(parentDocumentId);
    File newFile = new File(parentFile, displayName);
    int noConflictId = 2;
    while (newFile.exists()) {
      newFile = new File(parentFile, displayName + " (" + noConflictId++ + ")");
    }
    try {
      boolean ok = Document.MIME_TYPE_DIR.equals(mimeType) ? newFile.mkdir() : newFile.createNewFile();
      if (!ok) throw new FileNotFoundException("Failed to create document " + newFile.getPath());
    } catch (IOException e) {
      throw new FileNotFoundException("Failed to create document " + newFile.getPath());
    }
    return getDocIdForFile(newFile);
  }

  @Override
  public void deleteDocument(String documentId) throws FileNotFoundException {
    File f = getFileForDocId(documentId);
    if (f.equals(BASE_DIR)) throw new FileNotFoundException("Cannot delete the root");
    if (!deleteRecursive(f)) throw new FileNotFoundException("Failed to delete document " + documentId);
  }

  @Override
  public String renameDocument(String documentId, String displayName) throws FileNotFoundException {
    File f = getFileForDocId(documentId);
    if (f.equals(BASE_DIR)) throw new FileNotFoundException("Cannot rename the root");
    File target = new File(f.getParentFile(), displayName);
    if (target.exists()) throw new FileNotFoundException(target.getName() + " already exists");
    if (!f.renameTo(target)) throw new FileNotFoundException("Failed to rename " + documentId);
    return getDocIdForFile(target);
  }

  @Override
  public String getDocumentType(String documentId) throws FileNotFoundException {
    return getMimeType(getFileForDocId(documentId));
  }

  @Override
  public Cursor querySearchDocuments(String rootId, String query, String[] projection) throws FileNotFoundException {
    final MatrixCursor result = new MatrixCursor(projection != null ? projection : DEFAULT_DOCUMENT_PROJECTION);
    final LinkedList<File> pending = new LinkedList<>();
    pending.add(getFileForDocId(rootId));
    final String q = query == null ? "" : query.toLowerCase();
    while (!pending.isEmpty() && result.getCount() < 50) {
      final File file = pending.removeFirst();
      if (file.isDirectory()) {
        File[] kids = null;
        try { kids = file.listFiles(); } catch (SecurityException e) { }
        if (kids != null) Collections.addAll(pending, kids);
      } else if (file.getName().toLowerCase().contains(q)) {
        includeFile(result, null, file);
      }
    }
    return result;
  }

  @Override
  public boolean isChildDocument(String parentDocumentId, String documentId) {
    try {
      File parent = getFileForDocId(parentDocumentId).getCanonicalFile();
      File child = getFileForDocId(documentId).getCanonicalFile();
      return child.getPath().startsWith(parent.getPath() + "/");
    } catch (IOException e) {
      return false;
    }
  }

  private boolean deleteRecursive(File file) {
    if (file.isDirectory()) {
      File[] children = file.listFiles();
      if (children != null) {
        for (File child : children) {
          if (!deleteRecursive(child)) return false;
        }
      }
    }
    return file.delete();
  }

  private static String getDocIdForFile(File file) {
    return file.getAbsolutePath();
  }

  /** Document id = absolute path; anything outside the base directory is refused. */
  private static File getFileForDocId(String docId) throws FileNotFoundException {
    if (BASE_DIR == null) throw new FileNotFoundException("Base directory not available");
    final File f = (docId == null || docId.isEmpty()) ? BASE_DIR : new File(docId);
    try {
      String p = f.getCanonicalPath();
      if (!p.equals(BASE_DIR_PATH) && !p.startsWith(BASE_DIR_PATH + "/")) {
        throw new FileNotFoundException(docId + " is outside of the app folder");
      }
    } catch (IOException e) {
      throw new FileNotFoundException(docId + " not accessible");
    }
    if (!f.exists()) throw new FileNotFoundException(f.getAbsolutePath() + " not found");
    return f;
  }

  private static String getMimeType(File file) {
    if (file == null || file.isDirectory()) return Document.MIME_TYPE_DIR;
    String name = file.getName();
    int lastDot = name.lastIndexOf('.');
    if (lastDot >= 0) {
      String mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substring(lastDot + 1).toLowerCase());
      if (mime != null) return mime;
    }
    return "application/octet-stream";
  }

  private void includeFile(MatrixCursor result, String docId, File file) throws FileNotFoundException {
    if (docId == null) docId = getDocIdForFile(file);
    else file = getFileForDocId(docId);

    int flags = 0;
    boolean isRoot = file.equals(BASE_DIR);
    if (file.isDirectory()) {
      if (file.canWrite()) flags |= Document.FLAG_DIR_SUPPORTS_CREATE;
    } else if (file.canWrite()) {
      flags |= Document.FLAG_SUPPORTS_WRITE;
    }
    if (!isRoot && file.getParentFile() != null && file.getParentFile().canWrite()) {
      flags |= Document.FLAG_SUPPORTS_DELETE | Document.FLAG_SUPPORTS_RENAME;
    }
    final String mimeType = getMimeType(file);
    if (mimeType.startsWith("image/")) flags |= Document.FLAG_SUPPORTS_THUMBNAIL;

    final MatrixCursor.RowBuilder row = result.newRow();
    row.add(Document.COLUMN_DOCUMENT_ID, docId);
    row.add(Document.COLUMN_DISPLAY_NAME, file.getName());
    row.add(Document.COLUMN_SIZE, file.length());
    row.add(Document.COLUMN_MIME_TYPE, mimeType);
    row.add(Document.COLUMN_LAST_MODIFIED, file.lastModified());
    row.add(Document.COLUMN_FLAGS, flags);
  }
}
