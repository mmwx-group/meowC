package com.appshub.bettbox.plugins

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import java.io.File
import java.io.RandomAccessFile
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** 每个安装独立的 Keystore 包装密钥。仅密文写入禁止备份的应用目录。 */
internal object InstallationIdentity {

    @Synchronized
    fun readOrCreate(context: Context, subscriptionOrigin: String? = null): String {
        val origin = subscriptionOrigin ?: "mkcloud-v1"
        val alias = if (subscriptionOrigin == null) "meowx.mkcloud.v1" else "meowx.subscription.v1"
        val digest = MessageDigest.getInstance("SHA-256").digest(origin.toByteArray(Charsets.UTF_8))
        val dir = File(context.noBackupFilesDir, if (subscriptionOrigin == null) "mkcloud-identity" else "subscription-identity")
        check(dir.isDirectory || dir.mkdirs())
        return RandomAccessFile(File(dir, "lock"), "rw").use { lock ->
            lock.channel.lock().use {
                val file = AtomicFile(File(dir, encode(digest)))
                val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
                val key = store.getKey(alias, null) as? SecretKey ?: run {
                    check(dir.listFiles()?.all { it.name == "lock" } == true)
                    val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
                    generator.init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setKeySize(256).build())
                    generator.generateKey()
                }
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                val input = if (file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()) {
                    val sealed = file.readFully()
                    check(sealed.size == 60)
                    cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, sealed, 0, 12))
                    cipher.updateAAD(digest)
                    cipher.doFinal(sealed, 12, sealed.size - 12)
                } else {
                    val value = ByteArray(32).also { SecureRandom().nextBytes(it) }
                    cipher.init(Cipher.ENCRYPT_MODE, key)
                    cipher.updateAAD(digest)
                    val sealed = cipher.iv + cipher.doFinal(value)
                    check(sealed.size == 60)
                    val output = file.startWrite()
                    try {
                        output.write(sealed)
                        file.finishWrite(output)
                    } catch (error: Exception) {
                        file.failWrite(output)
                        throw error
                    }
                    check(file.readFully().contentEquals(sealed))
                    value
                }
                check(input.size == 32)
                try { encode(input) } finally { input.fill(0) }
            }
        }
    }

    private fun encode(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
}
