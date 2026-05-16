//
//  ContentView.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI

struct MainView: View {
    @State private var selectedImage: UIImage?
    @State private var encodedImage: UIImage?
    
    @State private var message: String = ""
    @State private var extractedMessage: String = ""
    
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showShareSheet = false

    var body: some View {
            NavigationView {
                ScrollView {
                    VStack(spacing: 20) {

                        Group {
                            if let image = encodedImage ?? selectedImage {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 300)
                                    .cornerRadius(16)
                            } else {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(height: 300)
                                    .overlay(Text("Выберите изображение"))
                            }
                        }

                        VStack(spacing: 12) {

                            Button("Фото из галереи") {
                                showPhotoPicker = true
                            }

                            Button("Сделать снимок") {
                                showCamera = true
                            }

                            Button("Загрузить из файлов") {
                                showFiles = true
                            }
                        }

                        TextField("Введите скрытый текст", text: $message)
                            .textFieldStyle(.roundedBorder)
                            .padding(.horizontal)

                        Button("Внедрить текст") {
                            encodeMessage()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Извлечь текст") {
                            decodeMessage()
                        }
                        .buttonStyle(.bordered)

                        if !extractedMessage.isEmpty {
                            VStack(alignment: .leading) {
                                Text("Извлечённый текст:")
                                    .font(.headline)

                                Text(extractedMessage)
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.gray.opacity(0.1))
                                    .cornerRadius(12)
                            }
                            .padding(.horizontal)
                        }

                        if encodedImage != nil {
                            Button("Экспортировать изображение") {
                                showShareSheet = true
                            }
                        }
                    }
                    .padding()
                }
                .navigationTitle("Steganography")
            }
            .sheet(isPresented: $showPhotoPicker) {
                ImagePicker(
                    image: $selectedImage,
                    sourceType: .photoLibrary
                )
            }

            .sheet(isPresented: $showCamera) {
                ImagePicker(
                    image: $selectedImage,
                    sourceType: .camera
                )
            }

            .sheet(isPresented: $showFiles) {
                FileImagePicker(image: $selectedImage)
            }
            .sheet(isPresented: $showShareSheet) {
                if let image = encodedImage {
                    ShareSheet(activityItems: [image])
                }
            }
        }

        private func encodeMessage() {
            guard let image = selectedImage else { return }

            do {
                let result = try SteganographyService.encode(
                    message: message,
                    into: image
                )

                encodedImage = result
            } catch {
                print(error.localizedDescription)
            }
        }

        private func decodeMessage() {
            guard let image = encodedImage ?? selectedImage else { return }

            do {
                extractedMessage = try SteganographyService.decode(from: image)
            } catch {
                print(error.localizedDescription)
            }
        }
}

// MARK: - Preview

#Preview {
    MainView()
}
