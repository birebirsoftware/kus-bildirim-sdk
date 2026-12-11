// React Native CLI otomatik bağlama: Android paket sınıfı. iOS'ta kus-react-native.podspec seçilir (adı klasörle aynı).
module.exports = {
  dependency: {
    platforms: {
      android: {
        packageImportPath: "import com.birebirsoft.kus.reactnative.KusBildirimPackage;",
        packageInstance: "new KusBildirimPackage()",
      },
    },
  },
};
